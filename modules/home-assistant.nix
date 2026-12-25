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
        extraComponents = [
          "default_config"
          "ecovacs"
          "esphome"
          "met"
          "remote_calendar"
        ];
        config = lib.mergeAttrsList [
          (lib.genAttrs [
            "assist_pipeline"
            "bluetooth"
            "conversation"
            "dhcp"
            "energy"
            "file"
            "go2rtc"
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
            http = {
              server_host = [ "127.0.0.1" ];
              server_port = port;
              use_x_forwarded_for = true;
              trusted_proxies = [ "127.0.0.1" ];
              login_attempts_threshold = 5;
            };
          }
        ];
      };
      systemd.services.home-assistant = {
        wants = [ "caddy.service" ];
        after = [ "caddy.service" ];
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
        web.apps.home = { inherit port; };
      };
    };
}
