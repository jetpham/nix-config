{
  config,
  frameworkKernelPkgs,
  lib,
  pkgs,
  ...
}:

let
  passwordLogin = {
    settings."org/gnome/login-screen" = {
      enable-password-authentication = true;
      enable-fingerprint-authentication = false;
    };
    lockAll = true;
  };
  t3codeServerPort = 3773;
  t3codeTailnetPort = 8443;
  t3codeStateDir = "/home/jet/.t3";
  configDirectory = "/home/jet/Documents/nix-config";
  pixel10TailscaleIpv4 = "100.106.98.89";
  pixel10TailscaleIpv6 = "fd7a:115c:a1e0::1433:6259";
  pixelTailnetPorts = "{ ${toString t3codeTailnetPort}, 5100-5199, 8080, 8096 }";
  t3codePair = pkgs.writeShellApplication {
    name = "t3code-pair";
    runtimeInputs = [ pkgs.t3code ];
    text = ''
      exec t3 auth pairing create \
        --base-dir ${t3codeStateDir} \
        --base-url https://framework.taile9e84e.ts.net:${toString t3codeTailnetPort} \
        "$@"
    '';
  };
in

{
  imports = [
    ../../modules/nixos/common
    ./hardware-configuration.nix
    ./jackett.nix
    ./jellyfin.nix
  ];

  networking.hostName = "framework";
  networking.modemmanager.enable = false;

  systemd.tmpfiles.settings."10-nixos-source"."/etc/nixos"."L+".argument = configDirectory;

  users.users.jet.extraGroups = [
    "dialout"
    "kvm"
  ];

  environment.systemPackages = [
    pkgs.android-tools
    pkgs.gh
    pkgs.glab
    pkgs.lsof
    pkgs.openssh
    pkgs.procps
    (pkgs.python3.withPackages (ps: [ ps.pygobject3 ]))
    t3codePair
  ];

  networking.firewall.extraInputRules = ''
    iifname "tailscale0" ip saddr ${pixel10TailscaleIpv4} tcp dport ${pixelTailnetPorts} accept
  ''
  + lib.optionalString config.networking.enableIPv6 ''
    iifname "tailscale0" ip6 saddr ${pixel10TailscaleIpv6} tcp dport ${pixelTailnetPorts} accept
  '';

  services.tailscale = {
    enable = true;
    openFirewall = true;
    useRoutingFeatures = "client";
    extraSetFlags = [
      "--operator=jet"
      "--exit-node-allow-lan-access=true"
    ];
  };
  systemd.services.tailscaled.environment.TS_DEBUG_FIREWALL_MODE = "nftables";
  systemd.services.tailscaled.serviceConfig.TimeoutStopSec = "10s";

  systemd.user.settings.Manager.DefaultTimeoutStopSec = "10s";

  systemd.settings.Manager.RebootWatchdogSec = "0";
  boot.initrd.systemd.settings.Manager.RebootWatchdogSec = "0";

  # The monotonic clock can advance during s2idle while logind is frozen.
  # A watchdog restart at wake can leave GNOME unable to reopen input devices.
  systemd.services.systemd-logind.serviceConfig.WatchdogSec = "0";

  services.fprintd.enable = false;
  programs.dconf.profiles = {
    gdm.databases = lib.mkBefore [ passwordLogin ];
    user.databases = lib.mkBefore [
      passwordLogin
      {
        settings."org/gnome/desktop/interface".enable-animations = false;
        lockAll = true;
      }
    ];
  };

  systemd.services.t3code = {
    description = "T3 Code server for jet";
    after = [ "network-online.target" ];
    wants = [ "network-online.target" ];
    wantedBy = [ "multi-user.target" ];
    # Restart atomically during activation so a test/switch cannot leave the
    # backend stopped between NixOS' separate stop and start phases.
    stopIfChanged = false;
    path = with pkgs; [
      bashInteractive
      coreutils
      gh
      git
      glab
      lsof
      nix
      nodejs_24
      openssh
      procps
      (python3.withPackages (ps: [ ps.pygobject3 ]))
      tailscale
      t3code
    ];
    # A manually launched server must release the database before systemd takes over.
    preStart = ''
      if [ -f ${t3codeStateDir}/userdata/state.sqlite ] &&
         lsof -t ${t3codeStateDir}/userdata/state.sqlite >/dev/null 2>&1; then
        echo "Another process has the T3 database open; close the existing T3 server first." >&2
        exit 1
      fi
      install -d -m 0700 ${t3codeStateDir}
    '';
    serviceConfig = {
      Type = "simple";
      User = "jet";
      WorkingDirectory = configDirectory;
      Environment = [
        "HOME=/home/jet"
        "T3CODE_HOME=${t3codeStateDir}"
        # System services do not inherit the login session's nix-ld variables.
        "NIX_LD=${config.environment.sessionVariables.NIX_LD}"
        "NIX_LD_LIBRARY_PATH=${config.environment.sessionVariables.NIX_LD_LIBRARY_PATH}"
      ];
      ExecStart = "${pkgs.t3code}/bin/t3 serve --host 127.0.0.1 --port ${toString t3codeServerPort} --base-dir ${t3codeStateDir} --no-browser ${configDirectory}";
      Restart = "always";
      RestartSec = 5;
      SuccessExitStatus = [ 130 ];
      # Let the server stop its supervised children before systemd kills any
      # leftovers. Signalling the whole group makes the device hub restart
      # during shutdown and can leave adb holding the service open.
      KillMode = "mixed";
    };
  };

  systemd.services.t3code-tailnet = {
    description = "Expose T3 Code on the framework tailnet";
    after = [
      "network-online.target"
      "t3code.service"
      "tailscaled.service"
    ];
    wants = [
      "network-online.target"
      "t3code.service"
      "tailscaled.service"
    ];
    wantedBy = [ "multi-user.target" ];
    path = with pkgs; [
      coreutils
      gnugrep
      tailscale
    ];
    preStart = ''
      for attempt in {1..60}; do
        if tailscale status --json --peers=false | grep -q '"BackendState": *"Running"'; then
          exit 0
        fi

        sleep 1
      done

      echo "Timed out waiting for Tailscale to reach Running state"
      exit 1
    '';
    serviceConfig = {
      Type = "oneshot";
      RemainAfterExit = true;
      ExecStart = "${pkgs.tailscale}/bin/tailscale serve --bg --https=${toString t3codeTailnetPort} http://127.0.0.1:${toString t3codeServerPort}";
      ExecStopPost = "-${pkgs.tailscale}/bin/tailscale serve --https=${toString t3codeTailnetPort} off";
      Restart = "on-failure";
      RestartSec = 5;
    };
  };

  programs.steam.enable = true;

  # Keep the built Framework kernel and its matching module packages.
  boot.kernelPackages = frameworkKernelPkgs.linuxPackages;

  # The first patch includes both DisplayID passthrough
  # and AMD's DSC rate-control corrections. Keep these in the flake.
  boot.kernelPatches = [
    {
      name = "vesa-dsc-bpp";
      patch = ./patches/vesa-dsc-bpp.patch;
    }
    {
      name = "amdgpu-beyond-dsc-slices";
      patch = ./patches/amdgpu-beyond-dsc-slices.patch;
    }
  ];

  # Match the Beyond's initial panel tables on the first modeset. Toggle
  # /sys/module/amdgpu/parameters/beyond_dsc_slices before the next lease.
  boot.kernelParams = [ "amdgpu.beyond_dsc_slices=1" ];

  boot.extraModulePackages = [
    (frameworkKernelPkgs.symlinkJoin {
      name = "v4l2loopback-modules";
      paths = [ config.boot.kernelPackages.v4l2loopback ];
      # The package's depmod indexes describe only this extra module and
      # collide with the kernel indexes when NixOS combines the module trees.
      postBuild = ''
        rm -f "$out"/lib/modules/*/modules.*
      '';
    })
  ];
  boot.kernelModules = [
    "v4l2loopback"
  ];
  boot.extraModprobeConfig = ''
    options v4l2loopback devices=1 video_nr=1 card_label="OBS Virtual Camera" exclusive_caps=1
  '';

  services.udev.extraRules = ''
    SUBSYSTEM=="usb", ENV{DEVTYPE}=="usb_device", ATTRS{idVendor}=="057e", ATTRS{idProduct}=="0337", MODE="0666"
    KERNEL=="hidraw*", ATTRS{idVendor}=="057e", ATTRS{idProduct}=="0337", MODE="0666", GROUP="input"
  '';

  fileSystems."/tmp" = {
    device = "tmpfs";
    fsType = "tmpfs";
    options = [
      "size=32G"
      "mode=1777"
      "nosuid"
      "nodev"
    ];
  };
}
