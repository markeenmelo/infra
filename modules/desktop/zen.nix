{ inputs, lib, ... }:
let
  mods = [
    "a6335949-4465-4b71-926c-4a52d34bc9c0" # Better Find Bar
    "72f8f48d-86b9-4487-acea-eb4977b18f21" # Better CtrlTab Panel
    "906c6915-5677-48ff-9bfc-096a02a72379" # Floating Status Bar
    "c6813222-6571-4ba6-8faf-58f3343324f6" # Disable Rounded Corners
    "f50841b2-5e4a-4534-985d-b7f7b96088c2" # NoHighlightSplit
  ];
  withPreferences = builtins.filter (
    uuid: builtins.pathExists "${themeStore}/themes/${uuid}/preferences.json"
  ) mods;
  themeStore = inputs.zen-theme-store;
  locked = lib.mapAttrs (
    _: Value: {
      inherit Value;
      Status = "locked";
    }
  );
  policies = {
    ExtensionSettings = {
      "*" = {
        installation_mode = "allowed";
        install_sources = [ "https://addons.mozilla.org/*" ];
      };
      "uBlock0@raymondhill.net" = {
        installation_mode = "force_installed";
        install_url = "https://addons.mozilla.org/firefox/downloads/latest/ublock-origin/latest.xpi";
        private_browsing = true;
      };
      "7esoorv3@alefvanoon.anonaddy.me" = {
        installation_mode = "force_installed";
        install_url = "https://addons.mozilla.org/firefox/downloads/latest/libredirect/latest.xpi";
        private_browsing = true;
      };
      "sponsorBlocker@ajay.app" = {
        installation_mode = "force_installed";
        install_url = "https://addons.mozilla.org/firefox/downloads/latest/sponsorblock/latest.xpi";
        default_area = "menupanel";
      };
      "addon@darkreader.org" = {
        installation_mode = "blocked";
      };
      "addon@simplelogin" = {
        installation_mode = "force_installed";
        install_url = "https://addons.mozilla.org/firefox/downloads/latest/simplelogin/latest.xpi";
        default_area = "navbar";
      };
      "floccus@handmadeideas.org" = {
        installation_mode = "force_installed";
        install_url = "https://addons.mozilla.org/firefox/downloads/latest/floccus/latest.xpi";
        default_area = "navbar";
      };
      "i@diygod.me" = {
        installation_mode = "force_installed";
        install_url = "https://addons.mozilla.org/firefox/downloads/latest/rsshub-radar/latest.xpi";
        default_area = "navbar";
      };
    };
    AutofillAddressEnabled = false;
    AutofillCreditCardEnabled = false;
    DisableFeedbackCommands = true;
    DisableFirefoxStudies = true;
    DisableTelemetry = true;
    DisableFirefoxAccounts = true;
    DontCheckDefaultBrowser = true;
    DNSOverHTTPS = {
      Enabled = false;
      Locked = true;
    };
    EnableTrackingProtection = {
      Value = true;
      Locked = true;
      Category = "strict";
      BaselineExceptions = true;
      ConvenienceExceptions = false;
    };
    FirefoxHome = {
      Search = true;
      TopSites = false;
      SponsoredTopSites = false;
      Highlights = false;
      Stories = false;
      SponsoredStories = false;
      Locked = true;
    };
    FirefoxSuggest = {
      WebSuggestions = false;
      SponsoredSuggestions = false;
      ImproveSuggest = false;
      Locked = true;
    };
    GenerativeAI = {
      Enabled = false;
      Locked = true;
    };
    HttpsOnlyMode = "enabled";
    NetworkPrediction = false;
    NoDefaultBookmarks = true;
    OfferToSaveLogins = false;
    OverrideFirstRunPage = "";
    OverridePostUpdatePage = "";
    PasswordManagerEnabled = false;
    SearchEngines = {
      Remove = [
        "Google"
        "Bing"
      ];
    };
    TranslateEnabled = false;
    Preferences = locked {
      "browser.urlbar.speculativeConnect.enabled" = false;
      "layout.spellcheckDefault" = 0;
      "media.videocontrols.picture-in-picture.enable-when-switching-tabs.enabled" = true;
      "network.prefetch-next" = false;
    };
    UserMessaging = {
      ExtensionRecommendations = false;
      FeatureRecommendations = false;
      UrlbarInterventions = false;
      SkipOnboarding = true;
      MoreFromMozilla = false;
      FirefoxLabs = false;
      Locked = true;
    };
  };
in
{
  flake.modules.homeManager.desktop =
    {
      config,
      pkgs,
      lib,
      osConfig,
      ...
    }:
    let
      inherit (osConfig.fonts.fontconfig) defaultFonts;
      zen = config.programs.zen-browser;
      profileDir = "${zen.profilesPath}/${zen.profiles.default.path}";
      json = pkgs.formats.json { };
      modList = lib.concatStringsSep " " mods;
      installMod =
        uuid:
        ''
          mkdir -p "$themes/${uuid}"
          cp -f ${themeStore}/themes/${uuid}/chrome.css "$themes/${uuid}/chrome.css"
        ''
        + lib.optionalString (builtins.elem uuid withPreferences) ''
          cp -f ${themeStore}/themes/${uuid}/preferences.json "$themes/${uuid}/preferences.json"
        '';
    in
    {
      imports = [ inputs.zen-browser.homeModules.beta ];
      programs.zen-browser = {
        enable = true;
        inherit policies;
        profiles.default = {
          userChrome = ''@import "${config.xdg.cacheHome}/noctalia/zen-browser/userChrome.css";'';
          userContent = ''
            @import "${config.xdg.cacheHome}/noctalia/zen-browser/userContent.css";
            @-moz-document url-prefix("moz-extension://") {
              .dark img[src^="/assets/miniflux-"] {
                filter: invert(1);
              }
            }
          '';
          settings = {
            "toolkit.legacyUserProfileCustomizations.stylesheets" = true;
            "zen.glance.activation-modifiers" = "none";
            "zen.glance.open-essential-external-links" = false;
            "zen.little-window.link-activation-method" = "none";
            "zen.view.compact.hide-tabbar" = true;
            "zen.view.compact.hide-toolbar" = true;
            "zen.view.compact.show-sidebar-and-toolbar-on-hover" = false;
            "zen.view.sidebar-expanded" = false;
            "font.name.monospace.x-western" = lib.head defaultFonts.monospace;
            "font.name.sans-serif.x-western" = lib.head defaultFonts.sansSerif;
            "font.name.serif.x-western" = lib.head defaultFonts.serif;
            "font.size.variable.x-western" = 20;
            "font.size.monospace.x-western" = 16;
          };
        };
      };
      programs.noctalia.settings.theme.templates.user = lib.genAttrs' [ "userChrome" "userContent" ] (
        sheet:
        lib.nameValuePair "zen-${sheet}" {
          input_path = pkgs.runCommand "zen-${sheet}.css" { } ''
            substitute ${inputs.noctalia-templates}/zen-browser/zen-${sheet}.css "$out" \
              --replace-fail '  * {' '  :root {'
          '';
          output_path = "${config.xdg.cacheHome}/noctalia/zen-browser/${sheet}.css";
        }
      );
      home.activation.zenMods = lib.hm.dag.entryAfter [ "linkGeneration" ] (
        ''
          if [[ -v DRY_RUN ]]; then
            echo "Would install ${toString (builtins.length mods)} Zen mods into ${profileDir}"
          else
            themes="${profileDir}/chrome/zen-themes"
            managed="${profileDir}/zen-mods-nix-managed"
            jsonFile="${profileDir}/zen-themes.json"
            mkdir -p "$themes"
            if [ -f "$managed" ]; then
              stale=""
              while read -r uuid; do
                [ -n "$uuid" ] || continue
                case " ${modList} " in
                  *" $uuid "*) ;;
                  *) stale="$stale $uuid"; rm -rf "$themes/$uuid" ;;
                esac
              done < "$managed"
              if [ -n "$stale" ] && [ -f "$jsonFile" ]; then
                if ${lib.getExe pkgs.jaq} --arg stale "''${stale# }" 'reduce ($stale | split(" ")[]) as $k (. ; del(.[$k]))' "$jsonFile" > "$jsonFile.tmp"; then
                  mv "$jsonFile.tmp" "$jsonFile"
                else
                  rm -f "$jsonFile.tmp"
                  echo "zen-mods: could not drop stale entries from $jsonFile" >&2
                fi
              fi
            fi
            ${lib.concatMapStringsSep "\n" installMod mods}
            printf '%s\n' ${modList} > "$managed"
          fi
        ''
        + lib.hm.generators.mkImpureConfigMerger {
          inherit pkgs;
          format = "json";
          empty = "{}";
          jqOperation = "$dynamic * $static";
          path = "${profileDir}/zen-themes.json";
          staticSettings = json.generate "zen-themes.json" (
            lib.genAttrs mods (
              uuid: builtins.fromJSON (builtins.readFile "${themeStore}/themes/${uuid}/theme.json")
            )
          );
        }
      );
      xdg.mimeApps = {
        enable = true;
        defaultApplications = lib.genAttrs [
          "application/pdf"
          "text/html"
          "x-scheme-handler/http"
          "x-scheme-handler/https"
        ] (_: "zen-beta.desktop");
      };
    };
}
