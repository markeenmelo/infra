{
  fleet.hosts.surface.module =
    { pkgs, ... }:
    {
      hardware = {
        cpu.intel.updateMicrocode = true;
        firmware = [ pkgs.linux-firmware ];
      };
      boot = {
        initrd.availableKernelModules = [ "sdhci_acpi" ];
        # shortcut: no boot with the i915 driver is known to work here, so the console runs on the firmware's framebuffer, without acceleration or brightness; upgrade when the dashboard needs either, by testing a boot without this
        kernelParams = [ "nomodeset" ];
      };
      services.logind.settings.Login = {
        HandleLidSwitch = "ignore";
        HandlePowerKey = "ignore";
      };
      systemd.targets.sleep.enable = false;
    };
}
