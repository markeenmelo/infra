{ config, ... }:
{
  fleet.hosts.beast.tailnetAddress = "100.80.10.86";
  fleet.hosts.beast.alwaysOn = false;
  fleet.hosts.beast.telemetry = {
    metrics = 9095;
    logs = 3104;
  };
  fleet.hosts.beast.module = {
    imports = with config.flake.modules.nixos; [
      storage
      circus-agent
      desktop
      gaming
      cache-client
      build-host
      github-token
      telemetry
      fwupd
      secure-boot
    ];
    system.stateVersion = "26.11";
  };
}
