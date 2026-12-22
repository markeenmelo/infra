{ inputs, ... }:
{
  flake.modules.homeManager.desktop =
    { lib, pkgs, ... }:
    let
      # shortcut: this test needs a GPU adapter, which the build sandbox has none of; drop the skip once upstream gates it on one
      rexia = inputs.rexia.packages.${pkgs.stdenv.hostPlatform.system}.default.overrideAttrs (old: {
        checkFlags = old.checkFlags or [ ] ++ [
          "--skip=ui::terminal::tests::row_band_paints_updated_character_on_the_same_frame"
        ];
      });
    in
    {
      home.packages = [ rexia ];
      programs.noctalia.settings.theme.templates.user.rexia = {
        input_path = "${rexia}/share/rexia/noctalia/rexia.toml";
        output_path = "$XDG_CONFIG_HOME/rexia/noctalia.toml";
      };
      programs.umbriel.settings.keybinds."Mod+Return" = {
        action = "spawn ${lib.getExe rexia}";
        repeat = false;
      };
    };
}
