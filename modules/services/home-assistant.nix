{ config, inputs, ... }:
let
  inherit (config.fleet) domain hosts;
  port = 8123;
  transcribePort = 10300;
  speakPort = 10200;
  # the Home Assistant user the tablet is signed in as, not an administrator
  tabletUser = "f5f3f4a5cf7e432c866bd1e2b270d988";
  tabletAddresses = [
    hosts.surface.tailnetAddress
    hosts.surface.tailnetAddress6
  ];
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
      pins = lib.importJSON ../../.tack/pins.lock.json;
      voice = lib.removeSuffix ".onnx" (baseNameOf pins.piper-voice.url);
      voiceFiles = pkgs.linkFarm "piper-voice" {
        "${voice}.onnx" = inputs.piper-voice;
        "${voice}.onnx.json" = inputs.piper-voice-config;
      };
    in
    {
      assertions = [
        {
          assertion =
            lib.replaceStrings [ "/raw/" ] [ "/resolve/" ] pins.piper-voice-config.url
            == "${pins.piper-voice.url}.json";
          message = "the piper-voice and piper-voice-config pins hold different voices or revisions: move both URLs in .tack/pins.toml, then run tack update voice.";
        }
      ];
      services.home-assistant = {
        enable = true;
        extraComponents = [
          "anthropic"
          "default_config"
          "ecovacs"
          "esphome"
          "met"
          "mqtt"
          "remote_calendar"
          "wyoming"
        ];
        customComponents = [
          (pkgs.callPackage ../../pkgs/ecovacs-login.nix { })
          (pkgs.callPackage ../../pkgs/blink-instant-events.nix { src = inputs.blink-instant-events; })
          pkgs.home-assistant-custom-components.auth_oidc
          pkgs.home-assistant-custom-components.frigate
          pkgs.home-assistant-custom-components.waste_collection_schedule
        ];
        customLovelaceModules = lib.attrValues {
          inherit (pkgs.home-assistant-custom-lovelace-modules) atomic-calendar-revive kiosk-mode;
          # shortcut: the card strips only the container's /media/frigate from thumbnail paths, so every preview fails, and browsers keep a card for a month per address, hence the entrypoint; drop once nixpkgs or the card handles NixOS's /var/lib/frigate
          advanced-camera-card =
            pkgs.home-assistant-custom-lovelace-modules.advanced-camera-card.overrideAttrs
              (old: {
                postPatch = old.postPatch + ''
                  substituteInPlace src/camera-manager/frigate/util.ts \
                    --replace-fail '\/media\/frigate\/' '\/var\/lib\/frigate\/'
                '';
                passthru.entrypoint = "advanced-camera-card.js?nixos";
              });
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
                    type = "custom:advanced-camera-card";
                    cameras = [
                      {
                        camera_entity = "camera.front_yard_tapo";
                        live_provider = "ha";
                        media.reviewed = "all";
                      }
                    ];
                    profiles = [ "low-performance" ];
                    media_gallery.controls.thumbnails.style = "overlay";
                    media_viewer.auto_play = [
                      "selected"
                      "visible"
                    ];
                    menu = {
                      style = "overlay";
                      buttons.timeline.enabled = true;
                    };
                    view.default_reset.after_interaction = true;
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
                  {
                    type = "custom:atomic-calendar-revive";
                    name = "Garbage";
                    entities = [ { entity = "calendar.garbage"; } ];
                    maxDaysToShow = 14;
                    showHours = false;
                    grid_options.columns = "full";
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
                    type = "timer-list";
                    entity = "timer_list.surface_timers";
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
                    type = "button";
                    name = "Restart tablet";
                    icon = "mdi:restart";
                    grid_options.columns = 4;
                    tap_action = {
                      action = "url";
                      url_path = "reboot:now";
                      confirmation.text = "Restart the tablet?";
                    };
                  }
                  {
                    type = "tile";
                    entity = "media_player.surface_media_player";
                    name = "Volume";
                    icon = "mdi:volume-high";
                    hide_state = true;
                    tap_action.action = "none";
                    icon_tap_action.action = "none";
                    grid_options.columns = "full";
                    features_position = "inline";
                    features = [ { type = "media-player-volume-slider"; } ];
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
            homeassistant = {
              external_url = "https://home.${domain}";
              internal_url = "https://home.${domain}";
              auth_providers = [
                {
                  type = "trusted_networks";
                  trusted_networks = tabletAddresses;
                  trusted_users = lib.genAttrs tabletAddresses (_: tabletUser);
                  allow_bypass_login = true;
                }
              ];
            };
            auth_oidc = {
              client_id = "home-assistant";
              discovery_url = "https://auth.${domain}/.well-known/openid-configuration";
              display_name = "Authelia";
              features = {
                automatic_user_linking = true;
                require_existing_user = true;
                include_groups_scope = false;
              };
            };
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
      services.wyoming = {
        faster-whisper.servers.home = {
          enable = true;
          sttLibrary = "sherpa";
          model = "${inputs.parakeet}";
          language = "en";
          uri = "tcp://127.0.0.1:${toString transcribePort}";
          zeroconf.enable = false;
          extraArgs = [ "--local-files-only" ];
        };
        piper.servers.home = {
          enable = true;
          inherit voice;
          uri = "tcp://127.0.0.1:${toString speakPort}";
          zeroconf.enable = false;
          extraArgs = [
            "--data-dir"
            "${voiceFiles}"
          ];
        };
      };
      hardware.bluetooth.enable = lib.mkForce false;
      systemd.services.home-assistant = {
        serviceConfig = lib.genAttrs [ "AmbientCapabilities" "CapabilityBoundingSet" ] (
          _: lib.mkForce [ "CAP_NET_RAW" ]
        );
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
        loopbackGuards.speech = {
          ports = [
            transcribePort
            speakPort
          ];
          users = [ "hass" ];
        };
        oidc.clients.home-assistant = {
          client_name = "Home Assistant";
          public = true;
          redirect_uris = [ "https://home.${domain}/auth/oidc/callback" ];
        };
        web = {
          apps.home = { inherit port; };
          clients.surface = {
            addresses = tabletAddresses;
            apps = [ "home" ];
          };
        };
      };
    };
}
