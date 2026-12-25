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
        # quirk 0x1130: digital microphone 1 on pin IN2N and 2 on IN2P, headset detection mode 3
        extraModprobeConfig = "options snd_soc_rt5645 quirk=0x1130";
      };
      services.logind.settings.Login = {
        HandleLidSwitch = "ignore";
        HandlePowerKey = "ignore";
      };
      systemd.targets.sleep.enable = false;
    };
}
