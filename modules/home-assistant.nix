{ config, ... }:
let
  inherit (config.fleet) domain hosts;
  port = 8123;
  transcribePort = 10300;
  speakPort = 10200;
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
      # shortcut: nothing moves the speech model or the voice, so a better one is swapped in by hand; follow them with tack once upstream tags them by version
      parakeet = pkgs.fetchzip {
        url = "https://github.com/k2-fsa/sherpa-onnx/releases/download/asr-models/sherpa-onnx-nemo-parakeet-tdt-0.6b-v3-int8.tar.bz2";
        hash = "sha256-uQ/Udq2GbyYId7Kkbh4bk2uPrFXQq7zoHMxxWs2+bZU=";
      };
      voice = "en_US-lessac-medium";
      voiceFiles = pkgs.linkFarm "piper-voice" (
        lib.mapAttrs
          (
            file: hash:
            pkgs.fetchurl {
              url = "https://huggingface.co/rhasspy/piper-voices/resolve/6f75de497640247e030d7607ac2a5fe335b6f8e9/en/en_US/lessac/medium/${file}";
              inherit hash;
            }
          )
          {
            "${voice}.onnx" = "sha256-Xv4J5pkCGHgnr2RuGm6dJp3udp+Yd9F7FrG0buqvAZ8=";
            "${voice}.onnx.json" = "sha256-7+GcQXvtBV8taZCCSMa6ZQ+hNbyGiw5quz2hgdq2kKA=";
          }
      );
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
          "spotify"
          "wyoming"
        ];
        customComponents = [
          (pkgs.callPackage ../pkgs/ecovacs-login.nix { })
          (pkgs.callPackage ../pkgs/spotify-search.nix { })
          pkgs.home-assistant-custom-components.frigate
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
          model = "${parakeet}";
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
        loopbackGuards.speech = {
          ports = [
            transcribePort
            speakPort
          ];
          users = [ "hass" ];
        };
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
