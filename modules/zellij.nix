{ inputs, ... }:
{
  flake.modules.homeManager.desktop = {
    programs.zellij = {
      enable = true;
      enableZshIntegration = false;
      settings = {
        theme = "noctalia";
        show_startup_tips = false;
      };
    };
    programs.noctalia.settings.theme.templates.user.zellij = {
      input_path = "${inputs.noctalia-templates}/zellij/zellij.kdl";
      output_path = "$XDG_CONFIG_HOME/zellij/themes/noctalia.kdl";
    };
  };
}
