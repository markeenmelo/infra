{
  config,
  inputs,
  lib,
  ...
}:
let
  operator = "tailscale:markeenmelo@github";
  inherit (config.fleet) rexPort;
in
{
  options.fleet.rexPort = lib.mkOption {
    type = lib.types.port;
    description = "Tailnet HTTPS port where Tailscale Serve hands each Rex host's login server to the operator's untagged devices; the `tofu` app hands it to `opentofu/tailscale` as `fleet.ports.rex`.";
  };
  config.fleet.rexPort = 7297;

  config.flake.modules.nixos.rex = {
    imports = [ inputs.rex.nixosModules.default ];
    users.users.marcos.linger = true;
    services.rex.loginServer = {
      enable = true;
      accounts.marcos.principals = [ operator ];
      defaults.${operator} = "marcos";
      tailscaleServe = {
        enable = true;
        httpsPort = rexPort;
      };
    };
    services.openssh.extraConfig = ''
      Match User marcos
        AllowStreamLocalForwarding local
        AllowTcpForwarding local
      Match all
    '';
  };

  config.flake.modules.nixos.operator-login.imports = [ config.flake.modules.nixos.rex ];

  config.flake.modules.nixos.server =
    { config, lib, ... }:
    {
      preservation.preserveAt."/persist".users = lib.mkIf (config.users.users ? marcos) {
        marcos.directories = [
          {
            directory = ".local/state/rex";
            mode = "0700";
          }
        ];
      };
    };

  config.flake.modules.homeManager.rex =
    {
      config,
      lib,
      pkgs,
      ...
    }:
    {
      imports = [ inputs.rex.homeManagerModules.default ];
      services.rex.enable = true;
      programs.rex.sshGuard = false;
      systemd.user.services.rex.Service = {
        ExecCondition = "${pkgs.runtimeShell} -c '! ${lib.getExe config.services.rex.package} server status --autostart=false'";
        UnsetEnvironment = [
          "__NIXOS_SET_ENVIRONMENT_DONE"
          "__HM_SESS_VARS_SOURCED"
        ];
      };
    };

  config.flake.modules.homeManager.base.imports = [ config.flake.modules.homeManager.rex ];

  config.flake.modules.homeManager.desktop =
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
            {
              keys = "ctrl+a>${keys}";
              inherit action;
            }
            // lib.optionalAttrs (args != null) { inherit args; };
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
