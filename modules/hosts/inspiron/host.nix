{ config, ... }:
{
  fleet.hosts.inspiron = {
    tailnetAddress = "100.114.47.76";
    alwaysOn = false;
    telemetry = {
      metrics = 9098;
      logs = 3106;
    };
    module = {
      imports = with config.flake.modules.nixos; [
        storage
        kiosk
        cache-client
        secure-boot
        fwupd
        telemetry
      ];
      system.stateVersion = "26.11";
      # shortcut: writing a boot entry to this Dell's firmware variables freezes it, so Limine installs to the fallback path; upgrade once a firmware update fixes efibootmgr there
      boot.loader = {
        efi.canTouchEfiVariables = false;
        limine.efiInstallAsRemovable = true;
      };
    };
  };
}
