{
  flake.modules.homeManager.base =
    { pkgs, ... }:
    {
      programs = {
        devenv.enable = true;
        zsh = {
          enable = true;
          autocd = true;
          autosuggestion.enable = true;
          syntaxHighlighting.enable = true;
          defaultKeymap = "emacs";
          history = {
            size = 50000;
            save = 50000;
            share = true;
            extended = true;
            ignoreDups = true;
            ignoreSpace = true;
            expireDuplicatesFirst = true;
          };
          initContent = ''
            sudo-command-line() {
              [[ -z $BUFFER ]] && zle up-history
              if [[ $BUFFER == sudo\ * ]]; then
                BUFFER=''${BUFFER#sudo }
                (( CURSOR = CURSOR > 5 ? CURSOR - 5 : 0 ))
              else
                BUFFER="sudo $BUFFER"
                (( CURSOR += 5 ))
              fi
            }
            autoload -Uz up-line-or-beginning-search down-line-or-beginning-search edit-command-line
            zle -N sudo-command-line
            zle -N up-line-or-beginning-search
            zle -N down-line-or-beginning-search
            zle -N edit-command-line

            WORDCHARS=''${WORDCHARS//\/}
            bindkey '^[^[' sudo-command-line
            bindkey '^[[1;5D' backward-word '^[[1;3D' backward-word
            bindkey '^[[1;5C' forward-word '^[[1;3C' forward-word
            bindkey '^[[H' beginning-of-line '^[OH' beginning-of-line
            bindkey '^[[F' end-of-line '^[OF' end-of-line
            bindkey '^[[3~' delete-char '^[[3;5~' kill-word '^H' backward-kill-word
            bindkey '^[[A' up-line-or-beginning-search '^[OA' up-line-or-beginning-search
            bindkey '^[[B' down-line-or-beginning-search '^[OB' down-line-or-beginning-search
            bindkey '^X^E' edit-command-line

            zstyle ':completion:*' menu select
            zstyle ':completion:*' matcher-list 'm:{a-zA-Z}={A-Za-z}'
            zstyle -e ':completion:*' list-colors 'reply=(''${(s.:.)LS_COLORS})'
          '';
        };
        starship = {
          enable = true;
          settings = {
            add_newline = false;
            format = "$directory$git_branch$git_status$nix_shell$cmd_duration$line_break$character";
          };
        };
        direnv = {
          enable = true;
          silent = true;
          nix-direnv.enable = true;
        };
        fzf.enable = true;
        vivid = {
          enable = true;
          activeTheme = "ansi";
        };
        zoxide.enable = true;
        eza = {
          enable = true;
          icons = "auto";
        };
        fd.enable = true;
        ripgrep.enable = true;
        bat = {
          enable = true;
          config.theme = "ansi";
        };
        delta = {
          enable = true;
          enableGitIntegration = true;
          options = {
            syntax-theme = "ansi";
            minus-style = "red";
            minus-emph-style = "red reverse";
            plus-style = "green";
            plus-emph-style = "green reverse";
          };
        };
        btop = {
          enable = true;
          settings = {
            color_theme = "TTY";
            theme_background = false;
          };
        };
        lazygit.enable = true;
        yazi = {
          enable = true;
          shellWrapperName = "y";
        };
      };
      xdg.configFile."yazi/theme.toml".source = pkgs.runCommand "yazi-theme.toml" { } ''
        awk '/^\[/ { icon = $0 == "[icon]" } icon' \
          ${pkgs.yazi-unwrapped.srcs.code_src}/yazi-config/preset/theme-dark.toml |
          sed -E 's/, fg = "#[0-9a-fA-F]{6}"//' >"$out"
        grep -q '^dirs' "$out"
        if grep -q '#[0-9a-fA-F]\{6\}' "$out"; then exit 1; fi
      '';
    };
}
