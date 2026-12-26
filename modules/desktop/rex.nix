{
  config,
  inputs,
  ...
}:
let
  operator = "tailscale:markeenmelo@github";
  rexPort = 7297;
in
{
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
      programs.rex = {
        sshGuard = false;
        config =
          let
            bind =
              keys: action: args:
              "rex.bind(${
                lib.concatMapStringsSep ", " (lib.generators.toLua { }) (
                  [
                    "ctrl+a>${keys}"
                    action
                  ]
                  ++ lib.optional (args != null) args
                )
              })";
            directions = {
              h = "left";
              j = "down";
              k = "up";
              l = "right";
            };
          in
          lib.concatLines (
            [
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
              (bind "[BracketLeft]" "pane.copy_mode.enter" null)
              (bind "s" "session.switch" null)
              (bind "shift+9" "session.previous" null)
              (bind "shift+0" "session.next" null)
            ]
            ++ lib.mapAttrsToList (key: direction: bind key "pane.focus" { inherit direction; }) directions
            ++ lib.mapAttrsToList (
              key: direction: bind "shift+${key}" "pane.resize" { inherit direction; }
            ) directions
            ++ map (index: bind (toString index) "client.tab.goto" { inherit index; }) (lib.range 1 9)
          );
      };
      systemd.user.services.rex.Service = {
        ExecCondition = "${pkgs.runtimeShell} -c '! ${lib.getExe config.services.rex.package} server status --autostart=false'";
        UnsetEnvironment = [
          "__NIXOS_SET_ENVIRONMENT_DONE"
          "__HM_SESS_VARS_SOURCED"
        ];
      };
    };

  config.flake.modules.homeManager.base.imports = [ config.flake.modules.homeManager.rex ];
}
