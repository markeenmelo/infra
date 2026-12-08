{ config, inputs, ... }:
{
  flake.modules.nixos.rex =
    { lib, pkgs, ... }:
    let
      inherit (inputs.rex.packages.${pkgs.stdenv.hostPlatform.system}) rex;
    in
    {
      environment.systemPackages = [ rex ];
      programs.ssh.extraConfig = lib.mkBefore ''
        Include ${rex}/share/rex/ssh_config.d/50-rex.conf
      '';
      services.openssh.extraConfig = ''
        Match User marcos
          AllowStreamLocalForwarding local
        Match all
      '';
      users.users.marcos.linger = true;
      systemd.user.services.rex = {
        description = "Rex server";
        wantedBy = [ "default.target" ];
        unitConfig.ConditionUser = "marcos";
        environment = {
          TERMINFO_DIRS = "${rex}/share/terminfo:";
          GODEBUG = "";
          REX_CGROUP_DELEGATED = "1";
        };
        serviceConfig = {
          Type = "notify";
          NotifyAccess = "main";
          ExecStart = "${lib.getExe rex} server run";
          Restart = "on-failure";
          RestartSec = "5s";
          KillMode = "mixed";
          OOMPolicy = "continue";
          OOMScoreAdjust = 0;
          Delegate = true;
          DelegateSubgroup = "server";
        };
      };
    };

  flake.modules.nixos.operator-login.imports = [ config.flake.modules.nixos.rex ];

  flake.modules.homeManager.desktop =
    { pkgs, ... }:
    {
      home.packages = [ inputs.rex-rune.packages.${pkgs.stdenv.hostPlatform.system}.default ];
    };
}
