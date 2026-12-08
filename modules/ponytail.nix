{
  flake.modules.homeManager.ponytail =
    { pkgs, ... }:
    {
      xdg.configFile."ponytail/config.json" = {
        source = (pkgs.formats.json { }).generate "ponytail-config.json" { defaultMode = "ultra"; };
        force = true;
      };
    };
}
