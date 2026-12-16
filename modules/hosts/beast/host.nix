{ config, ... }:
{
  fleet.hosts.beast.nixpkgs = "nixpkgs";
  fleet.hosts.beast.tailnetAddress = "100.80.10.86";
  fleet.hosts.beast.alwaysOn = false;
  fleet.hosts.beast.telemetry = {
    metrics = 9095;
    logs = 3104;
  };
  fleet.hosts.beast.module = {
    imports = with config.flake.modules.nixos; [
      desktop
      claude
      gaming
      remote-builds
      github-token
      telemetry
      fwupd
      secure-boot
      fan2go
      wifi
    ];
    system.stateVersion = "26.11";
  };
}
