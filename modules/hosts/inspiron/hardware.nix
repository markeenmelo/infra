{
  fleet.hosts.inspiron.module =
    { pkgs, ... }:
    {
      hardware = {
        cpu.amd.updateMicrocode = true;
        firmware = [ pkgs.linux-firmware ];
      };
      boot.initrd.availableKernelModules = [
        "nvme"
        "xhci_pci"
        "ahci"
        "usb_storage"
        "sd_mod"
      ];
      boot.kernelModules = [ "kvm-amd" ];
    };
}
