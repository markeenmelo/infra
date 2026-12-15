{ inputs, ... }:
{
  flake.modules.homeManager.desktop =
    { pkgs, ... }:
    let
      rexia = inputs.rexia.packages.${pkgs.stdenv.hostPlatform.system}.default;
    in
    {
      home.packages = [ rexia ];
      programs.noctalia.settings.theme.templates.user.rexia = {
        input_path = "${rexia}/share/rexia/noctalia/rexia.toml";
        output_path = "$XDG_CONFIG_HOME/rexia/noctalia.toml";
      };
    };
}
