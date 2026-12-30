# shortcut: nixpkgs does not package this integration, so this builds it from its pin; use nixpkgs' and drop this file and the pin once it ships it
{
  lib,
  buildHomeAssistantComponent,
  home-assistant,
  src,
}:
buildHomeAssistantComponent {
  owner = "rohanjariwala03";
  domain = "blink_instant_events";
  inherit ((lib.importJSON ../.tack/pins.lock.json).blink-instant-events) version;
  inherit src;

  dependencies = with home-assistant.python3Packages; [
    blinkpy
    firebase-messaging
  ];
}
