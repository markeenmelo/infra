{
  fleet.hosts.surface.module =
    { pkgs, ... }:
    {
      hardware = {
        cpu.intel.updateMicrocode = true;
        firmware = [ pkgs.linux-firmware ];
        graphics.extraPackages = [ pkgs.intel-vaapi-driver ];
      };
      boot = {
        initrd.availableKernelModules = [ "sdhci_acpi" ];
        kernelParams = [ "module_blacklist=dw_dmac" ];
        # quirk 0x1130: digital microphone 1 on pin IN2N and 2 on IN2P, headset detection mode 3
        extraModprobeConfig = "options snd_soc_rt5645 quirk=0x1130";
        kernel.sysctl = {
          "kernel.panic_on_oops" = 1;
          "kernel.panic" = 10;
        };
      };
      services.logind.settings.Login = {
        HandleLidSwitch = "ignore";
        HandlePowerKey = "lock";
      };
      systemd.targets.sleep.enable = false;
    };
}
