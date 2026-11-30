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
      # shortcut: writing a boot entry to this Dell's firmware variables froze the installer twice, so Limine installs to the fallback path; fwupd's UEFI capsule updates write such entries too and may freeze it the same way; upgrade once efibootmgr is shown to work from the installed system
      boot.loader = {
        efi.canTouchEfiVariables = false;
        limine.efiInstallAsRemovable = true;
      };
    };
  };
}
