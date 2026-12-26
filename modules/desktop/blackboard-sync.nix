{ config, inputs, ... }:
let
  package = pkgs: pkgs.callPackage ../../pkgs/blackboard-sync.nix { inherit inputs; };
in
{
  flake.checks.${config.fleet.hosts.thinkpad.system}.blackboard-sync =
    package config.flake.nixosConfigurations.thinkpad.pkgs;

  flake.modules.homeManager.desktop =
    { lib, pkgs, ... }:
    {
      home.packages = [ (package pkgs) ];
      systemd.user.services.blackboard-sync = {
        Unit = {
          Description = "Download course material from Blackboard";
          After = [ "graphical-session.target" ];
          PartOf = [ "graphical-session.target" ];
          ConditionPathExists = "%E/blackboard_sync";
          X-RestartIfChanged = false;
        };
        Service = {
          ExecStart = lib.getExe (package pkgs);
          Restart = "on-failure";
          RestartSec = 30;
        };
        Install.WantedBy = [ "graphical-session.target" ];
      };
    };
}
