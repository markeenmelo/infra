{ config, ... }:
{
  fleet.hosts.inspiron = {
    nixpkgs = "nixpkgs";
    tailnetAddress = "100.114.47.76";
    alwaysOn = false;
    telemetry = {
      metrics = 9098;
      logs = 3106;
    };
    module = {
      imports = with config.flake.modules.nixos; [
        kid-desktop
        cache-client
        secure-boot
        fwupd
        telemetry
      ];
      system.stateVersion = "26.11";
    };
  };
}
