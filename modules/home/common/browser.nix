{
  config,
  pkgs,
  ...
}:

let
  zenRoutingPython = pkgs.python3.withPackages (ps: [ ps.lz4 ]);
  firefoxAddons = pkgs.nur.repos.rycee.firefox-addons;
  autoTabDiscard = firefoxAddons.auto-tab-discard;
  pangramAiDetection = firefoxAddons.buildFirefoxXpiAddon {
    pname = "pangram-ai-detection";
    version = "2.3.2";
    addonId = "pangram-ai-detection@pangram.com";
    url = "https://addons.mozilla.org/firefox/downloads/file/4857576/pangram_ai_detection-2.3.2.xpi";
    sha256 = "sha256-9czraG9oWmEtO/m9YJhqcA69Ezjt+BiFPy1auFuII90=";
    meta = with pkgs.lib; {
      homepage = "https://www.pangram.com/solutions/chrome-extension";
      description = "Detect AI-written text on web pages and social feeds";
      license = licenses.unfree;
      mozPermissions = [
        "activeTab"
        "contextMenus"
        "storage"
        "scripting"
        "clipboardRead"
        "webRequest"
        "webNavigation"
        "http://*/*"
        "https://*/*"
        "<all_urls>"
      ];
      platforms = platforms.all;
    };
  };
  zenQolExtensions = with firefoxAddons; [
    ublock-origin
    onepassword-password-manager
    sponsorblock
    youtube-recommended-videos
    darkreader
    vimium
    return-youtube-dislikes
    react-devtools
    firefox-color
    pay-by-privacy
    # bypass-paywalls-clean
    translate-web-pages
    user-agent-string-switcher
    wappalyzer
    control-panel-for-twitter
    copy-selected-tabs-to-clipboard
    dearrow
    violentmonkey
    tst-indent-line
    pangramAiDetection
  ];
in
{
  # Zen stores the external-link destination in its writable Space Routing file.
  home.activation.zenExternalLinks = config.lib.dag.entryAfter [ "linkGeneration" ] ''
    run ${zenRoutingPython}/bin/python3 ${./scripts/zen-external-links.py} \
      "${config.xdg.configHome}/zen/default/zen-space-routing.jsonlz4"
  '';

  programs.zen-browser = {
    enable = true;
    policies = {
      # Apply the discard policy to every Zen profile.
      ExtensionSettings.${autoTabDiscard.addonId} = {
        installation_mode = "force_installed";
        install_url = "file://${autoTabDiscard}/share/mozilla/extensions/{ec8030f7-c20a-464f-9b0e-13a3a9e97384}/${autoTabDiscard.addonId}.xpi";
      };
      # Auto Tab Discard 0.7.7 schema.json / worker/core/prefs.mjs: managed
      # settings supply defaults; choices saved in its options take precedence.
      # Leave whitelist unset so any user-defined exemptions remain intact.
      "3rdparty".Extensions.${autoTabDiscard.addonId} = {
        mode = "time-based";
        period = 15 * 60; # seconds; checked every period / 3 (five minutes)
        number = 0; # no minimum tab-count gate
        battery = false; # run on AC as well as battery
        idle = false; # tab inactivity, independent of system idle state
        audio = true; # audible tabs and picture-in-picture
        form = true;
        pinned = true;
        "startup-pinned" = false;
        "memory-enabled" = false; # do not bypass protections for memory usage
      };
      DisableTelemetry = true;
      DisableFirefoxStudies = true;
      DisablePocket = true;
      DontCheckDefaultBrowser = true;
      DisableAppUpdate = true;
      DisableMasterPasswordCreation = true;
      DisablePasswordReveal = true;
      DisableProfileImport = true;
      ExtensionUpdate = false;
      OfferToSaveLogins = false;
      DisableFirefoxAccounts = true;
      DisableFormHistory = true;
      DisableSafeMode = true;
      DisableSetDesktopBackground = true;
      EnableTrackingProtection = {
        Value = true;
        Locked = true;
        Cryptomining = true;
        Fingerprinting = true;
      };
      HardwareAcceleration = true;
      NoDefaultBookmarks = true;
      PasswordManagerEnabled = false;
      SearchEngines = {
        Default = "Google";
        PreventInstalls = false;
        Remove = [ "SearXNG" ];
      };
      Preferences = {
        "gfx.wayland.hdr" = {
          Value = false;
          Status = "locked";
        };
        "gfx.wayland.hdr.force-enabled" = {
          Value = false;
          Status = "locked";
        };
        "zen.theme.border-radius" = 0;
        "zen.theme.content-element-separation" = 0;
      };
    };
    profiles.default = {
      isDefault = true;
      settings = {
        "identity.fxaccounts.enabled" = false;
        "browser.search.suggest.enabled" = true;
        "browser.urlbar.quicksuggest.enabled" = false;
        "browser.urlbar.quicksuggest.shouldShowOnboardingDialog" = false;
        "browser.urlbar.suggest.quicksuggest.nonsponsored" = false;
        "browser.urlbar.suggest.quicksuggest.sponsored" = false;
        "browser.urlbar.suggest.searches" = true;
        "font.default.ja" = "sans-serif";
        "font.default.ko" = "sans-serif";
        "font.default.x-unicode" = "sans-serif";
        "font.default.x-western" = "sans-serif";
        "font.default.zh-CN" = "sans-serif";
        "font.default.zh-HK" = "sans-serif";
        "font.default.zh-TW" = "sans-serif";
        "font.name-list.emoji" = "Noto Color Emoji";
        "font.name.monospace.ja" = "Noto Sans Mono CJK JP";
        "font.name.monospace.ko" = "Noto Sans Mono CJK KR";
        "font.name.monospace.x-unicode" = "CommitMono Nerd Font";
        "font.name.monospace.x-western" = "CommitMono Nerd Font";
        "font.name.monospace.zh-CN" = "Noto Sans Mono CJK SC";
        "font.name.monospace.zh-HK" = "Noto Sans Mono CJK HK";
        "font.name.monospace.zh-TW" = "Noto Sans Mono CJK TC";
        "font.name.sans-serif.ja" = "Noto Sans CJK JP";
        "font.name.sans-serif.ko" = "Noto Sans CJK KR";
        "font.name.sans-serif.x-unicode" = "Atkinson Hyperlegible Next";
        "font.name.sans-serif.x-western" = "Atkinson Hyperlegible Next";
        "font.name.sans-serif.zh-CN" = "Noto Sans CJK SC";
        "font.name.sans-serif.zh-HK" = "Noto Sans CJK HK";
        "font.name.sans-serif.zh-TW" = "Noto Sans CJK TC";
        "font.name.serif.ja" = "Noto Serif CJK JP";
        "font.name.serif.ko" = "Noto Serif CJK KR";
        "font.name.serif.x-unicode" = "Noto Serif";
        "font.name.serif.x-western" = "Noto Serif";
        "font.name.serif.zh-CN" = "Noto Serif CJK SC";
        "font.name.serif.zh-HK" = "Noto Serif CJK HK";
        "font.name.serif.zh-TW" = "Noto Serif CJK TC";
        # Forced Wayland HDR can blank/checkerboard during fast WebRender scrolls.
        "gfx.wayland.hdr" = false;
        "gfx.wayland.hdr.force-enabled" = false;
        "toolkit.legacyUserProfileCustomizations.stylesheets" = true;
        "ui.prefersReducedMotion" = 1;
        "zen.theme.border-radius" = 0;
        "zen.theme.content-element-separation" = 0;
        "zen.view.compact.show-sidebar-and-toolbar-on-hover" = true;
        "zen.little-window.urlbar-opens-new-window" = false;
        "zen.little-window.link-activation-method" = "none";
      };
      userChrome = ''
        @-moz-document url("chrome://browser/content/browser.xhtml") {
          /* Single-toolbar navigation lives in the sidebar. Remove the spare
             window-controls strip so hovering the top edge cannot reveal it. */
          :root[zen-single-toolbar="true"]:not([customizing])
            #zen-appcontent-navbar-wrapper {
            display: none !important;
          }

          @media -moz-pref("zen.view.compact.hide-toolbar") {
            :root[zen-compact-mode="true"]:not([customizing]):not([inDOMFullscreen="true"]):not([zen-single-toolbar="true"])
              #zen-appcontent-navbar-wrapper:not([has-popup-menu]):not([zen-compact-mode-active]) {
              pointer-events: none !important;
            }

            :root[zen-compact-mode="true"]:not([customizing]):not([inDOMFullscreen="true"]):not([zen-single-toolbar="true"])
              #zen-appcontent-navbar-wrapper[zen-has-hover]:not([has-popup-menu]):not([zen-compact-mode-active]) {
              height: var(--zen-element-separation) !important;
              overflow: clip !important;
            }

            :root[zen-compact-mode="true"]:not([customizing]):not([inDOMFullscreen="true"]):not([zen-single-toolbar="true"])
              #zen-appcontent-navbar-wrapper[zen-has-hover]:not([has-popup-menu]):not([zen-compact-mode-active])
              #urlbar:not([breakout-extend="true"]) {
              opacity: 0 !important;
              pointer-events: none !important;
            }

            :root[zen-compact-mode="true"]:not([customizing]):not([inDOMFullscreen="true"]):not([zen-single-toolbar="true"])
              #zen-appcontent-navbar-wrapper[zen-has-hover]:not([has-popup-menu]):not([zen-compact-mode-active])
              #zen-appcontent-navbar-container {
              opacity: 0 !important;
            }

            :root[zen-compact-mode="true"]:not([customizing]):not([inDOMFullscreen="true"]):not([zen-single-toolbar="true"])
              #zen-appcontent-navbar-wrapper[zen-has-hover]:not([has-popup-menu]):not([zen-compact-mode-active])
              .titlebar-buttonbox-container {
              max-height: 0 !important;
            }
          }
        }
      '';
      extensions.packages = zenQolExtensions;
      search = {
        default = "google";
        privateDefault = "google";
        force = true;
        engines = {
          "Google Basic" = {
            urls = [
              {
                template = "https://www.google.com/search?gbv=1&q={searchTerms}&udm=14&pws=0&filter=0&nfpr=1&hl=en&gl=US&safe=active";
              }
            ];
            definedAliases = [
              "@gb"
              "@gnj"
            ];
          };
        };
      };
    };
  };
}
