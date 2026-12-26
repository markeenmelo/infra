{ inputs, ... }:
{
  flake.modules.homeManager.desktop = { config, pkgs, ... }: {
    programs.zellij = {
      enable = true;
      enableZshIntegration = false;
      settings = {
        theme = "noctalia";
        default_layout = "compact";
        pane_frames = false;
        simplified_ui = true;
        session_indicator = false;
        scroll_buffer_size = 50000;
        copy_on_select = true;
        show_startup_tips = false;
        show_release_notes = false;
        session_name = "main";
        attach_to_session = true;
        ui.pane_frames.hide_session_name = true;
        plugins.compact-bar = {
          _props.location = "file:${config.xdg.configHome}/zellij/plugins/zjstatus.wasm";
          format_left = " {tabs}";
          format_right = "{mode} ";
          tab_normal = "#[fg=bright_black]{index} {name}{fullscreen_indicator}{floating_indicator}   ";
          tab_active = "#[fg=blue,bold]{index} {name}{fullscreen_indicator}{floating_indicator}   ";
          tab_fullscreen_indicator = " 󰊓";
          tab_floating_indicator = " 󰉈";
          mode_normal = "";
          mode_tmux = "#[fg=yellow,bold]{name}";
          mode_default_to_mode = "tmux";
        };
      };
      extraConfig = ''
        keybinds {
          unbind "Ctrl b" "Ctrl g" "Ctrl h" "Ctrl n" "Ctrl o" "Ctrl p" "Ctrl q" "Ctrl s" "Ctrl t"
          unbind "Alt f" "Alt n" "Alt i" "Alt o" "Alt h" "Alt j" "Alt k" "Alt l" "Alt p" "Alt Shift p"
          unbind "Alt Left" "Alt Right" "Alt Up" "Alt Down" "Alt =" "Alt +" "Alt -" "Alt [" "Alt ]"
          shared_except "tmux" "locked" {
            bind "Ctrl a" { SwitchToMode "Tmux"; }
          }
          tmux {
            bind "Ctrl a" { Write 1; SwitchToMode "Normal"; }
            bind "v" { NewPane "Right"; SwitchToMode "Normal"; }
            bind "-" { NewPane "Down"; SwitchToMode "Normal"; }
            bind "H" { Resize "Increase Left"; }
            bind "J" { Resize "Increase Down"; }
            bind "K" { Resize "Increase Up"; }
            bind "L" { Resize "Increase Right"; }
            bind "P" { SwitchToMode "Pane"; }
            bind "t" { SwitchToMode "Tab"; }
            bind "r" { SwitchToMode "Resize"; }
            bind "m" { SwitchToMode "Move"; }
            bind "s" { SwitchToMode "Session"; }
            bind "1" { GoToTab 1; SwitchToMode "Normal"; }
            bind "2" { GoToTab 2; SwitchToMode "Normal"; }
            bind "3" { GoToTab 3; SwitchToMode "Normal"; }
            bind "4" { GoToTab 4; SwitchToMode "Normal"; }
            bind "5" { GoToTab 5; SwitchToMode "Normal"; }
            bind "6" { GoToTab 6; SwitchToMode "Normal"; }
            bind "7" { GoToTab 7; SwitchToMode "Normal"; }
            bind "8" { GoToTab 8; SwitchToMode "Normal"; }
            bind "9" { GoToTab 9; SwitchToMode "Normal"; }
          }
        }
      '';
    };
    xdg.configFile."zellij/plugins/zjstatus.wasm".source = pkgs.zellijPlugins.zjstatus;
    programs.noctalia.settings.theme.templates.user.zellij = {
      input_path = "${inputs.noctalia-templates}/zellij/zellij.kdl";
      output_path = "$XDG_CONFIG_HOME/zellij/themes/noctalia.kdl";
    };
  };
}
