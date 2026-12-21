{ ... }:

{
  networking.networkmanager = {
    enable = true;
    settings = {
      main.firewall-backend = "nftables";
      connection."wifi.powersave" = 2;
      device."wifi.scan-rand-mac-address" = false;
    };
  };

  networking.firewall.enable = true;
  networking.nftables.enable = true;

  services.resolved = {
    enable = true;
    # Avahi handles mDNS and DNS-SD on this host.
    settings.Resolve.MulticastDNS = false;
  };
  services.avahi = {
    enable = true;
    nssmdns4 = true;
    openFirewall = true;
  };
}
