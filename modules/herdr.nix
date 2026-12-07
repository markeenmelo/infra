{ inputs, ... }:
{
  flake.modules.homeManager.desktop =
    {
      config,
      lib,
      pkgs,
      ...
    }:
    let
      inherit (config.stylix) fonts;
      json = pkgs.formats.json { };
    in
    {
      home.packages = [ pkgs.herdr-desktop ];
      programs.noctalia.settings.theme.templates.user.herdr = {
        input_path = "${inputs.noctalia-templates}/herdr-app/noctalia.json";
        output_path = "$XDG_CONFIG_HOME/herdr-app/themes/noctalia.json";
      };
      home.activation.herdrDesktopSettings = lib.hm.dag.entryAfter [ "linkGeneration" ] (
        lib.hm.generators.mkImpureConfigMerger {
          inherit pkgs;
          format = "json";
          empty = "{}";
          jqOperation = "$dynamic * $static";
          path = "${config.xdg.configHome}/herdr-app/settings.json";
          staticSettings = json.generate "herdr-app-settings.json" {
            theme = "noctalia";
            font = fonts.monospace.name;
            font_size = fonts.sizes.terminal;
            ui_font = fonts.sansSerif.name;
            telemetry = false;
          };
          mode = "600";
        }
      );
    };
}
