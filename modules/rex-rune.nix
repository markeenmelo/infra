{ inputs, ... }:
{
  flake.modules.homeManager.desktop =
    { lib, pkgs, ... }:
    let
      color = role: ''"{{colors.${role}.default.hex}}"'';
      ansi =
        lib.concatMap
          (
            tone:
            map (hue: color "terminal_${tone}_${hue}") [
              "black"
              "red"
              "green"
              "yellow"
              "blue"
              "magenta"
              "cyan"
              "white"
            ]
          )
          [
            "normal"
            "bright"
          ];
    in
    {
      home.packages = [ inputs.rex-rune.packages.${pkgs.stdenv.hostPlatform.system}.default ];
      xdg.configFile."rex-rune/shortcuts.json".text =
        let
          bind =
            keys: action: args:
            lib.filterAttrs (_: value: value != null) {
              keys = "ctrl+a>${keys}";
              inherit action args;
            };
          directions = {
            h = "left";
            j = "down";
            k = "up";
            l = "right";
          };
        in
        builtins.toJSON {
          shortcuts = [
            (bind "ctrl+a" "pane.send_key" { key = "ctrl+a"; })
            (bind "v" "pane.split" { direction = "right"; })
            (bind "[Minus]" "pane.split" { direction = "down"; })
            (bind "c" "client.tab.new" null)
            (bind "n" "client.tab.next" null)
            (bind "p" "client.tab.previous" null)
            (bind "[Comma]" "client.tab.rename" null)
            (bind "o" "pane.focus_next" null)
            (bind "x" "pane.close" null)
            (bind "z" "pane.zoom" null)
            (bind "[BracketLeft]" "pane.copy_mode" null)
            (bind "s" "session.switch" null)
            (bind "shift+9" "session.previous" null)
            (bind "shift+0" "session.next" null)
          ]
          ++ lib.mapAttrsToList (key: direction: bind key "pane.focus" { inherit direction; }) directions
          ++ lib.mapAttrsToList (
            key: direction: bind "shift+${key}" "pane.resize" { inherit direction; }
          ) directions
          ++ map (index: bind (toString index) "client.tab.goto" { inherit index; }) (lib.range 1 9);
        };
      programs.noctalia.settings.theme.templates.user.rex-rune = {
        input_path = pkgs.writeText "rex-rune-noctalia" ''
          name = "Noctalia"
          ground = ${color "terminal_background"}
          ink = ${color "terminal_foreground"}
          accent = ${color "primary"}
          danger = ${color "error"}
          terminal_selection = ${color "terminal_selection_bg"}

          [terminal]
          cursor = ${color "terminal_cursor"}
          ansi = [${lib.concatStringsSep ", " ansi}]
        '';
        output_path = "$XDG_CONFIG_HOME/rex-rune/themes/noctalia.toml";
      };
    };
}
