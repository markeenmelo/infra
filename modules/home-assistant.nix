{ config, ... }:
let
  inherit (config.fleet) domain hosts;
  port = 8123;
in
{
  flake.modules.nixos.home-assistant =
    {
      config,
      lib,
      pkgs,
      ...
    }:
    let
      httpStorage = (pkgs.formats.json { }).generate "home-assistant-http.json" {
        version = 1;
        key = "http";
        data = {
          server_host = [ "127.0.0.1" ];
          server_port = port;
          use_x_forwarded_for = true;
          trusted_proxies = [ "127.0.0.1" ];
          login_attempts_threshold = 5;
        };
      };
      rooms = {
        bedroom = {
          name = "Bedroom";
          icon = "mdi:bed";
        };
        corridor = {
          name = "Corridor";
          icon = "mdi:door-open";
        };
        kids_room = {
          name = "Kids room";
          icon = "mdi:teddy-bear";
        };
        living_room = {
          name = "Living room";
          icon = "mdi:sofa";
        };
        study = {
          name = "Study";
          icon = "mdi:desk";
        };
      };
    in
    {
      services.home-assistant = {
        enable = true;
        extraComponents = [
          "default_config"
          "ecovacs"
          "esphome"
          "met"
          "mqtt"
          "remote_calendar"
        ];
        customComponents = [
          (pkgs.callPackage ../pkgs/ecovacs-login.nix { })
          pkgs.home-assistant-custom-components.frigate
        ];
        customLovelaceModules = lib.attrValues {
          inherit (pkgs.home-assistant-custom-lovelace-modules) atomic-calendar-revive kiosk-mode;
        };
        lovelaceConfig.views = [
          {
            title = "Family";
            type = "sections";
            max_columns = 3;
            sections = [
              {
                type = "grid";
                column_span = 2;
                cards = [
                  {
                    type = "picture-entity";
                    entity = "camera.front_yard_tapo";
                    camera_view = "live";
                    show_name = false;
                    show_state = false;
                    grid_options.columns = "full";
                  }
                  {
                    type = "weather-forecast";
                    entity = "weather.home";
                    forecast_type = "daily";
                  }
                  {
                    type = "custom:atomic-calendar-revive";
                    entities = [ { entity = "calendar.family"; } ];
                    maxDaysToShow = 2;
                    showNoEventDays = true;
                    showMultiDay = true;
                    grid_options.columns = 12;
                  }
                ];
              }
              {
                type = "grid";
                cards = [
                  {
                    type = "clock";
                    clock_size = "large";
                    grid_options.columns = "full";
                  }
                  {
                    type = "tile";
                    entity = "vacuum.kitchen_empreguete";
                    name = "Empreguete";
                    grid_options.columns = "full";
                    features = [
                      {
                        type = "vacuum-commands";
                        commands = [
                          "start_pause"
                          "return_home"
                          "locate"
                        ];
                      }
                    ];
                  }
                ]
                ++ lib.mapAttrsToList (area: room: {
                  type = "button";
                  inherit (room) name icon;
                  grid_options.columns = 4;
                  tap_action = {
                    action = "perform-action";
                    perform_action = "vacuum.clean_area";
                    target.entity_id = "vacuum.kitchen_empreguete";
                    data.cleaning_area_id = [ area ];
                  };
                }) rooms
                ++ [
                  {
                    type = "picture-entity";
                    entity = "image.kitchen_empreguete_map";
                    show_name = false;
                    show_state = false;
                    fit_mode = "contain";
                    grid_options = {
                      columns = "full";
                      rows = 4;
                    };
                  }
                ];
              }
            ];
          }
        ];
        config = lib.mergeAttrsList [
          (lib.genAttrs [
            "assist_pipeline"
            "bluetooth"
            "conversation"
            "dhcp"
            "energy"
            "file"
            "history"
            "logbook"
            "media_source"
            "mobile_app"
            "my"
            "ssdp"
            "stream"
            "sun"
            "usage_prediction"
            "usb"
            "webhook"
            "zeroconf"
          ] (_: { }))
          {
            homeassistant.external_url = "https://home.${domain}";
            lovelace.dashboards.nixos-lovelace = {
              mode = "yaml";
              filename = "ui-lovelace.yaml";
              title = "Family";
              icon = "mdi:home-heart";
              show_in_sidebar = true;
            };
          }
        ];
      };
      systemd.services.home-assistant = {
        wants = [ "caddy.service" ];
        after = [ "caddy.service" ];
        preStart = ''
          install -Dm600 ${httpStorage} ${config.services.home-assistant.configDir}/.storage/http
        '';
      };
      preservation.preserveAt."/persist".directories = [
        {
          directory = config.services.home-assistant.configDir;
          user = "hass";
          group = "hass";
          mode = "0700";
        }
      ];
      fleet = {
        web = {
          apps.home = { inherit port; };
          clients.surface = {
            addresses = [
              hosts.surface.tailnetAddress
              hosts.surface.tailnetAddress6
            ];
            apps = [ "home" ];
          };
        };
      };
    };
}
