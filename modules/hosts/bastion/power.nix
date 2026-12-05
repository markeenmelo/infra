{
  fleet.hosts.bastion.module = {
    boot = {
      kernelParams = [ "consoleblank=60" ];
      kernel.sysctl = {
        "kernel.nmi_watchdog" = 0;
        "vm.dirty_writeback_centisecs" = 1500;
      };
    };
    services = {
      power-profiles-daemon.enable = true;
      udev.extraRules = ''
        ACTION=="add", SUBSYSTEM=="pci", ATTR{class}!="0x020000", ATTR{power/control}="auto"
      '';
    };
  };
}
