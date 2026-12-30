{
  config,
  inputs,
  lib,
  ...
}:
let
  inherit (config.fleet) domain paseoUrl;
  inherit ((lib.importJSON ../../.tack/pins.lock.json).shelltint) version;
  helper =
    pkgs:
    pkgs.callPackage ../../pkgs/shelltint.nix {
      inherit version;
      src = inputs.shelltint;
      sites = {
        telegram = "web.telegram.org";
        discord = "discord.com";
        aurral = "aurral.${domain}";
        hermes = "hermes.${domain}";
        forgejo = "git.${domain}";
        miniflux = "news.${domain}";
        jellyfin = "jellyfin.${domain}";
        grafana = "grafana.${domain}";
        invidious = "youtube.${domain}";
        sonarr = "sonarr.${domain}";
        radarr = "radarr.${domain}";
        prowlarr = "prowlarr.${domain}";
        actual = "budget.${domain}";
        homeassistant = "home.${domain}";
        authelia = "auth.${domain}";
        opencloud = "cloud.${domain}";
        mealie = "recipes.${domain}";
        start = "start.${domain}";
        blackboard = "learn.senecapolytechnic.ca";
        paseo = lib.head (builtins.match "https://([^:/]+).*" paseoUrl);
      };
    };
  roles = [
    "background"
    "on_background"
    "surface"
    "on_surface"
    "surface_variant"
    "on_surface_variant"
    "surface_dim"
    "surface_bright"
    "surface_container_lowest"
    "surface_container_low"
    "surface_container"
    "surface_container_high"
    "surface_container_highest"
    "primary"
    "on_primary"
    "primary_container"
    "on_primary_container"
    "secondary"
    "on_secondary"
    "secondary_container"
    "on_secondary_container"
    "tertiary"
    "on_tertiary"
    "tertiary_container"
    "on_tertiary_container"
    "error"
    "on_error"
    "error_container"
    "on_error_container"
    "outline"
    "outline_variant"
  ];
in
{
  flake.checks.${config.fleet.hosts.thinkpad.system}.shelltint =
    helper config.flake.nixosConfigurations.thinkpad.pkgs;

  flake.modules.homeManager.desktop =
    {
      config,
      lib,
      pkgs,
      ...
    }:
    {
      programs.zen-browser = {
        nativeMessagingHosts = [ (helper pkgs) ];
        policies.ExtensionSettings."shelltint@jazzmedo" = {
          installation_mode = "force_installed";
          # 5474830: the add-on site's file id of this version, moved by hand with the pin
          install_url = "https://addons.mozilla.org/firefox/downloads/file/5474830/shelltint-${version}.xpi";
          updates_disabled = true;
          default_area = "menupanel";
        };
        profiles.default = {
          settings."zen.theme.disable-lightweight" = false;
          userChrome = lib.mkAfter ''
            :root[lwtheme] {
              --base: var(--toolbar-background-color);
              --surface: color-mix(in srgb, var(--toolbar-background-color), var(--panel-background-color));
              --overlay: var(--panel-background-color);
              --hl_low: var(--toolbar-field-border-color);
              --hl_med: var(--toolbar-field-background-color-focus);
              --hl_high: var(--toolbar-field-background-color-focus);
              --outline: var(--sidebar-border-color);
              --subtle: color-mix(in srgb, var(--tab-text-color-selected) 75%, var(--toolbar-background-color));
              --text: var(--tab-text-color-selected);
              --primary: var(--lwt-tab-line-color);
              --secondary: color-mix(in srgb, var(--lwt-tab-line-color) 70%, var(--tab-text-color-selected));
            }
            :root[lwtheme] :is(panel, menupopup, dialog) {
              --subtle: color-mix(in srgb, var(--panel-text-color) 75%, var(--panel-background-color));
              --text: var(--panel-text-color);
            }
          '';
        };
      };
      programs.noctalia.settings.theme.templates.user.shelltint = {
        input_path = pkgs.writeText "shelltint.json" (
          builtins.toJSON {
            mode = "{{ mode }}";
            colors = lib.genAttrs roles (
              role: lib.genAttrs [ "dark" "light" ] (mode: "{{colors.${role}.${mode}.hex}}")
            );
          }
        );
        output_path = "${config.xdg.cacheHome}/shelltint/sources/noctalia.json";
      };
      home.activation.shelltintSettings = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
        settings="${config.xdg.configHome}/shelltint/settings.json"
        [[ -e $settings ]] || run install -Dm644 ${
          pkgs.writeText "shelltint-settings.json" (
            builtins.toJSON {
              version = 1;
              paletteSource = "noctalia";
              toolbarStyle = "vivid";
              siteInstances = {
                searxng = [ "search.${domain}" ];
                homepage = [ "start.${domain}" ];
              };
            }
          )
        } "$settings"
      '';
    };
}
