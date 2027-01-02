{ config, lib, ... }:
let
  inherit (config.fleet) domain paseoUrl;
  keys = [
    {
      key = "Mod+A";
      url = paseoUrl;
    }
    {
      key = "Mod+H";
      url = "https://hermes.${domain}";
    }
    {
      key = "Mod+S";
      url = "https://aurral.${domain}";
    }
  ];
  pins = [
    {
      name = "Telegram";
      url = "https://web.telegram.org";
    }
    {
      name = "WhatsApp";
      url = "https://web.whatsapp.com";
    }
    {
      name = "Discord";
      url = "https://discord.com/app";
    }
  ];
in
{
  flake.modules.homeManager.desktop =
    { config, ... }:
    {
      programs.umbriel.settings.keybinds = lib.listToAttrs (
        map (
          app:
          lib.nameValuePair app.key {
            action = "spawn ${lib.getExe config.programs.zen-browser.package} ${app.url}";
            repeat = false;
          }
        ) keys
      );
      programs.zen-browser.profiles.default.pins = lib.listToAttrs (
        lib.imap1 (
          position: app:
          lib.nameValuePair app.name {
            inherit (app) url;
            inherit position;
            isEssential = true;
          }
        ) pins
      );
    };
}
