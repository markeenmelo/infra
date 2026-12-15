{
  fleet.hosts.beast.module =
    {
      config,
      lib,
      pkgs,
      ...
    }:
    let
      openrgb = config.services.hardware.openrgb;
      curve = (pkgs.formats.yaml { }).generate "fan2go.yaml" {
        dbPath = "/var/lib/fan2go/fan2go.db";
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
      systemd.services.fan2go = {
        description = "fan2go with beast's fan curve";
        wantedBy = [ "multi-user.target" ];
        after = [ "systemd-modules-load.service" ];
        serviceConfig = {
          ExecStart = "${lib.getExe pkgs.fan2go} -c ${curve} --no-style";
          Restart = "always";
          RestartSec = 10;
          StateDirectory = "fan2go";
        };
      };
      preservation.preserveAt."/persist".directories = [
        "/var/lib/OpenRGB"
        "/var/lib/fan2go"
      ];
    };
}
