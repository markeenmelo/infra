{ config, ... }:
let
  inherit (config.fleet) domain;
  port = 8123;
in
{
  flake.modules.nixos.home-assistant =
    { config, lib, ... }:
    {
      services.home-assistant = {
        enable = true;
        config = {
          default_config = { };
          homeassistant.external_url = "https://home.${domain}";
          http = {
            server_host = [ "127.0.0.1" ];
            server_port = port;
            use_x_forwarded_for = true;
            trusted_proxies = [ "127.0.0.1" ];
            login_attempts_threshold = 5;
          };
          calendar = [
            {
              platform = "caldav";
              url = "https://cloud.${domain}/caldav/";
              username = "kitchen";
              password = "!secret caldav_token";
              calendars = [ "Family" ];
              days = 7;
            }
          ];
        };
      };
      systemd.services.home-assistant = {
        wants = [ "caddy.service" ];
        after = [ "caddy.service" ];
        serviceConfig.LoadCredential = "secrets.yaml:${
          config.sops.templates."home-assistant-secrets.yaml".path
        }";
        preStart = lib.mkAfter ''
          ln -sfn "$CREDENTIALS_DIRECTORY/secrets.yaml" ${config.services.home-assistant.configDir}/secrets.yaml
        '';
      };
      sops = {
        secrets.home-assistant-caldav-token = {
          key = "home-assistant/caldav-token";
          restartUnits = [ "home-assistant.service" ];
        };
        templates."home-assistant-secrets.yaml" = {
          content = "caldav_token: ${builtins.toJSON config.sops.placeholder.home-assistant-caldav-token}";
          restartUnits = [ "home-assistant.service" ];
        };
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
        people.kitchen = {
          displayname = "Kitchen";
          oidc = true;
          groups = [ "opencloudUser" ];
        };
        web.apps.home = { inherit port; };
        loopbackGuards.home-assistant = {
          ports = [ port ];
          users = [ config.services.caddy.user ];
        };
      };
    };
}
