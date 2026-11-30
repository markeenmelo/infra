{
  fleet.hosts.inspiron.module = {
    disko.devices.disk.os.device = "/dev/disk/by-id/nvme-BC711_NVMe_SK_hynix_512GB__FYACN05331160CP3N";
    # shortcut: writing a boot entry to this Dell's firmware variables froze the installer twice, so Limine installs to the fallback path; fwupd's UEFI capsule updates write such entries too and may freeze it the same way; upgrade once efibootmgr is shown to work from the installed system
    boot.loader = {
      efi.canTouchEfiVariables = false;
      limine.efiInstallAsRemovable = true;
    };
  };
}
