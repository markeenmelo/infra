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
    # shortcut: the rex pin packages its prebuilt binary against unstable, so a server on nixpkgs-stable carries a second set of its libraries; give it a pin that follows nixpkgs-stable once that copy costs more than a pin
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
}
