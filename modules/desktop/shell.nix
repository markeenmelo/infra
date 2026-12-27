{ config, ... }:
let
  bastion = config.flake.nixosConfigurations.bastion;
  inherit (config.flake.modules.homeManager) tools;
in
{
  # shortcut: checks the x86_64 build of the light shell, so an aarch64-only perl dependency still reaches edge; upgrade when CI builds aarch64
  flake.checks.${config.fleet.hosts.bastion.system}.light-shell-perlless =
    bastion.pkgs.runCommand "light-shell-perlless" { }
      ''
        grep -E -- '^/nix/store/[a-z0-9]{32}-[^/]*perl' ${
          bastion.pkgs.closureInfo {
            rootPaths = [ bastion.config.home-manager.users.marcos.home.activationPackage ];
          }
        }/store-paths && status=0 || status=$?
        case $status in
          0)
            echo "the light shell pulls perl, which edge's perlless profile refuses" >&2
            exit 1
            ;;
          1) touch $out ;;
          *) exit "$status" ;;
        esac
      '';

  flake.modules.homeManager.base =
    { lib, ... }:
    {
      programs = {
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
          initContent = lib.mkMerge [
            (lib.mkBefore ''
              PROMPT='%B%F{green}%m%f%b %F{cyan}%2~%f %B%(?.%F{green}.%F{red})❯%f%b '
            '')
            ''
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
            ''
          ];
        };
        neovim = {
          enable = lib.mkDefault true;
          defaultEditor = true;
          viAlias = true;
          vimAlias = true;
          withNodeJs = false;
          withPython3 = false;
          withRuby = false;
          waylandSupport = false;
        };
        fzf.enable = true;
        zoxide.enable = true;
      };
    };

  flake.modules.homeManager.tools =
    { pkgs, ... }:
    {
      home.packages = [
        pkgs.jaq
        pkgs.ouch
      ];
      programs = {
        zsh.setOptions = [ "TRANSIENT_RPROMPT" ];
        starship = {
          enable = true;
          settings = {
            add_newline = false;
            format = "$hostname$directory$character";
            right_format = "$git_branch$git_status$nix_shell$cmd_duration";
            hostname = {
              ssh_only = false;
              format = "[󰒋 $hostname]($style) ";
            };
            directory = {
              truncation_length = 2;
              read_only = " 󰌾";
              format = "[ $path]($style)[$read_only]($read_only_style) ";
            };
            character = {
              success_symbol = "[❯](bold green)";
              error_symbol = "[❯](bold red)";
            };
            git_branch.format = " [ $branch]($style)";
            git_status.format = "( [$all_status$ahead_behind]($style))";
            nix_shell.format = " []($style)";
            cmd_duration.format = " [󱎫 $duration]($style)";
          };
        };
        vivid = {
          enable = true;
          activeTheme = "ansi";
        };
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
        btop = {
          enable = true;
          settings = {
            color_theme = "TTY";
            theme_background = false;
          };
        };
      };
    };

  flake.modules.homeManager.dev =
    { lib, pkgs, ... }:
    {
      imports = [ tools ];
      programs = {
        neovim.enable = false;
        btop.settings = {
          presets = "cpu:0:default,proc:0:default mem:0:default,net:0:default,proc:0:default";
        };
        fastfetch = {
          enable = true;
          settings = {
            logo = {
              source = "nixos_small";
              color = lib.genAttrs [ "1" "2" "3" "4" "5" "6" ] (_: "default");
            };
            display = {
              color = "default";
              separator = "  ";
            };
            modules = [
              "title"
              "os"
              "kernel"
              "wm"
              "terminal"
              "memory"
              "uptime"
            ];
          };
        };
        # shortcut: devenv is off while nixpkgs' build fails against libgit2 2.0 and its own flake builds part of itself during evaluation, which the checks refuse; set devenv.enable = true once cache.nixos.org has it
        direnv = {
          enable = true;
          silent = true;
          nix-direnv.enable = true;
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
        lazygit.enable = true;
        yazi = {
          enable = true;
          shellWrapperName = "y";
        };
      };
      xdg.configFile."yazi/theme.toml".source = pkgs.runCommand "yazi-theme.toml" { } ''
        cat >"$out" <<'EOF'
        [tabs]
        sep_inner = { open = " ", close = " " }
        sep_outer = { open = " ", close = " " }

        [indicator]
        padding = { open = " ", close = " " }

        [status]
        sep_left = { open = " ", close = " " }
        sep_right = { open = " ", close = " " }
        EOF
        awk '/^\[/ { icon = $0 == "[icon]" } icon' \
          ${pkgs.yazi-unwrapped.srcs.code_src}/yazi-config/preset/theme-dark.toml |
          sed -E 's/, fg = "#[0-9a-fA-F]{6}"//' >>"$out"
        grep -q '^dirs' "$out"
        if grep -q '#[0-9a-fA-F]\{6\}' "$out"; then exit 1; fi
      '';
    };
}
