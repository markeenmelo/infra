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

  config.flake.modules.nixos.rex =
    { config, pkgs, ... }:
    {
      imports = [ inputs.rex.nixosModules.default ];
      # shortcut: copies services.rex from the Rex flake's home-manager-module.nix, since bastion has no Home Manager; use rex.homeManagerModules.default once every Rex host has it, or the NixOS module's option if it gains a per-user server
      systemd.user.services.rex = {
        description = "Rex server";
        wantedBy = [ "default.target" ];
        unitConfig.ConditionUser = "marcos";
        environment = {
          TERMINFO_DIRS = "${config.services.rex.package}/share/terminfo:";
          GODEBUG = "";
          REX_CGROUP_DELEGATED = "1";
        };
        serviceConfig = {
          Type = "notify";
          NotifyAccess = "main";
          ExecCondition = "${pkgs.runtimeShell} -c '! ${lib.getExe config.services.rex.package} server status --autostart=false'";
          ExecStart = "${lib.getExe config.services.rex.package} server run";
          UnsetEnvironment = [
            "__NIXOS_SET_ENVIRONMENT_DONE"
            "__HM_SESS_VARS_SOURCED"
          ];
          Restart = "on-failure";
          RestartSec = "5s";
          KillMode = "mixed";
          OOMPolicy = "continue";
          OOMScoreAdjust = 0;
          Delegate = true;
          DelegateSubgroup = "server";
        };
      };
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

  config.flake.modules.homeManager.desktop =
    { pkgs, ... }:
    {
      home.packages = [ inputs.rex-rune.packages.${pkgs.stdenv.hostPlatform.system}.default ];
    };
}
