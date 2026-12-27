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
      color = role: "{{colors.${role}.default.hex}}";
      ansi = [
        "normal_black"
        "normal_red"
        "normal_green"
        "normal_yellow"
        "normal_blue"
        "normal_magenta"
        "normal_cyan"
        "normal_white"
        "bright_black"
        "bright_red"
        "bright_green"
        "bright_yellow"
        "bright_blue"
        "bright_magenta"
        "bright_cyan"
        "bright_white"
      ];
    in
    {
      programs.ghostty = {
        enable = true;
        settings = {
          command = lib.getExe config.programs.zellij.package;
          config-file = "?${config.xdg.configHome}/ghostty/themes/noctalia";
          font-family = lib.head osConfig.fonts.fontconfig.defaultFonts.monospace;
          font-size = 15;
          background-opacity = 0.85;
          window-padding-x = 14;
          window-padding-y = 12;
          window-decoration = false;
          confirm-close-surface = false;
        };
      };
      programs.luciole.settings.browser.terminal_command =
        "${lib.getExe config.programs.ghostty.package} --command=${lib.getExe config.programs.zsh.package}";
      programs.noctalia.settings.theme.templates.user.ghostty = {
        input_path = pkgs.writeText "ghostty-noctalia" (
          lib.concatStrings (
            lib.imap0 (i: name: "palette = ${toString i}=${color "terminal_${name}"}\n") ansi
          )
          + ''
            background = ${color "terminal_background"}
            foreground = ${color "terminal_foreground"}
            cursor-color = ${color "terminal_cursor"}
            selection-background = ${color "terminal_selection_bg"}
            selection-foreground = ${color "terminal_selection_fg"}
          ''
        );
        output_path = "$XDG_CONFIG_HOME/ghostty/themes/noctalia";
        post_hook = "${lib.getExe' pkgs.procps "pkill"} -USR2 -x 'ghostty|\\.ghostty-wrappe' || true";
      };
    };
}
