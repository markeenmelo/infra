{ config, ... }:
{
  fleet.hosts.surface = {
    tailnetAddress = "100.106.24.126";
    tailnetAddress6 = "fd7a:115c:a1e0::5d2c:1880";
    alwaysOn = false;
    telemetry = {
      metrics = 9094;
      logs = 3107;
    };
    module = {
      imports = with config.flake.modules.nixos; [
        operator-login
        niks3-cache
        secure-boot
        telemetry
      ];
      nix.settings.max-jobs = 0;
      preservation.preserveAt."/persist".users.marcos.directories = [
        {
          directory = ".local/state/rex";
          mode = "0700";
        }
      ];
      system.stateVersion = "26.11";
    };
  };
}
