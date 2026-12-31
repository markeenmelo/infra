# shortcut: nixpkgs does not package this integration, so this builds it from its pin; use nixpkgs' and drop this file and the pin once it ships it
{
  lib,
  buildHomeAssistantComponent,
  home-assistant,
  src,
}:
let
  inherit (home-assistant.python3Packages) adb-shell;
in
buildHomeAssistantComponent {
  owner = "mhoogenbosch";
  domain = "pipup";
  inherit ((lib.importJSON ../.tack/pins.lock.json).pipup) version;
  inherit src;

  dependencies = [ adb-shell ] ++ adb-shell.optional-dependencies.async;
}
