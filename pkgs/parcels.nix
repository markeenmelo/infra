# shortcut: nixpkgs does not package this integration, so this builds it from its pin; use nixpkgs' and drop this file and the pin once it ships it
{
  lib,
  buildHomeAssistantComponent,
  home-assistant,
  src,
}:
buildHomeAssistantComponent {
  owner = "debarrylt";
  domain = "parcels";
  inherit (lib.importJSON "${src}/custom_components/parcels/manifest.json") version;
  inherit src;

  dependencies = [ home-assistant.python3Packages.pyseventeentrack ];
}
