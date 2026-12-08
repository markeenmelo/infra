{ inputs, ... }:
{
  flake.modules.homeManager.desktop =
    {
      config,
      lib,
      osConfig,
      pkgs,
      ...
    }:
    let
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
            font = lib.head osConfig.fonts.fontconfig.defaultFonts.monospace;
            font_size = 14;
            ui_font = config.gtk.font.name;
            telemetry = false;
          };
          mode = "600";
        }
      );
    };
}
