{
  fleet.hosts.beast.module =
    { config, ... }:
    let
      openrgb = config.services.hardware.openrgb;
      fan2go = {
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
                { "50" = "0%"; }
                { "70" = "40%"; }
                { "85" = "100%"; }
              ];
            };
          }
        ];
        fans =
          map
            (
              { channel, minPwm }:
              {
                id = "fan${toString channel}";
                hwmon = {
                  platform = "nct6798";
                  rpmChannel = channel;
                  pwmChannel = channel;
                };
                curve = "quiet";
                neverStop = true;
                inherit minPwm;
                startPwm = 120;
                maxPwm = 255;
                pwmMap.identity = { };
                setPwmToGetPwmMap.identity = { };
              }
            )
            [
              {
                channel = 1;
                minPwm = 32;
              }
              {
                channel = 2;
                minPwm = 48;
              }
              {
                channel = 3;
                minPwm = 48;
              }
            ];
      };
    in
    {
      fleet.fan2go = fan2go;
      boot.kernelModules = [ "nct6775" ];
      services.hardware.openrgb = {
        enable = true;
        motherboard = "intel";
        startupProfile = "off";
      };
      fleet.loopbackGuards.openrgb = {
        ports = [ openrgb.server.port ];
        users = [
          "root"
          "marcos"
        ];
      };
      preservation.preserveAt."/persist".directories = [
        "/var/lib/OpenRGB"
      ];
    };
}
