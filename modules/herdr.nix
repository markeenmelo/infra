{
  flake.modules.nixos.operator-login =
    { pkgs, ... }:
    {
      environment.systemPackages = [ pkgs.herdr-core ];
      users.users.marcos.linger = true;
    };

  flake.modules.homeManager.base = {
    programs.herdr = {
      enable = true;
      settings = {
        onboarding = false;
        theme.name = "terminal";
        update = {
          version_check = false;
          manifest_check = false;
        };
        keys.prefix = "ctrl+a";
      };
    };
  };

  flake.modules.homeManager.desktop =
    {
      config,
      lib,
      pkgs,
      ...
    }:
    let
      c = config.lib.stylix.colors.withHashtag;
      inherit (config.stylix) fonts;
      json = pkgs.formats.json { };
    in
    {
      home.packages = [ pkgs.herdr-desktop ];
      xdg.configFile."herdr-app/themes/stylix.json".source = json.generate "herdr-stylix.json" {
        background = c.base00;
        foreground = c.base05;
        selection = c.base02;
        cursor = c.base05;
        ansi = map (n: c.${n}) [
          "base00"
          "base08"
          "base0B"
          "base0A"
          "base0D"
          "base0E"
          "base0C"
          "base05"
          "base03"
          "base08"
          "base0B"
          "base0A"
          "base0D"
          "base0E"
          "base0C"
          "base07"
        ];
      };
      home.activation.herdrDesktopSettings = lib.hm.dag.entryAfter [ "linkGeneration" ] (
        lib.hm.generators.mkImpureConfigMerger {
          inherit pkgs;
          format = "json";
          empty = "{}";
          jqOperation = "$dynamic * $static";
          path = "${config.xdg.configHome}/herdr-app/settings.json";
          staticSettings = json.generate "herdr-app-settings.json" {
            theme = "stylix";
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
