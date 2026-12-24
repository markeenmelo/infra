{
  fleet.hosts.bastion.module = {
    fleet.fan2go = {
      tempRollingWindowSize = 100;
      sensors = [
        {
          id = "cpu";
          hwmon = {
            platform = "coretemp";
            index = 1;
          };
        }
      ];
      curves = [
        {
          id = "quiet";
          linear = {
            sensor = "cpu";
            steps = [
              { "75" = "0%"; }
              { "85" = "25%"; }
              { "95" = "100%"; }
            ];
          };
        }
        {
          id = "rear";
          linear = {
            sensor = "cpu";
            steps = [
              { "50" = "0%"; }
              { "65" = "60%"; }
              { "85" = "60%"; }
              { "95" = "100%"; }
            ];
          };
        }
      ];
      fans = [
        {
          id = "cpu";
          hwmon = {
            platform = "it8613";
            rpmChannel = 2;
            pwmChannel = 2;
          };
          curve = "quiet";
          neverStop = true;
          minPwm = 40;
          startPwm = 128;
          maxPwm = 255;
          pwmMap.identity = { };
          setPwmToGetPwmMap.identity = { };
        }
        {
          id = "rear";
          hwmon = {
            platform = "it8613";
            rpmChannel = 3;
            pwmChannel = 3;
          };
          curve = "rear";
          neverStop = true;
          minPwm = 96;
          startPwm = 96;
          maxPwm = 255;
          pwmMap.identity = { };
          setPwmToGetPwmMap.identity = { };
        }
      ];
    };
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
        ACTION!="remove", SUBSYSTEM=="powercap", KERNEL=="intel-rapl:0", ATTR{constraint_0_power_limit_uw}="12000000", ATTR{constraint_1_power_limit_uw}="15000000"
      '';
    };
  };
}
