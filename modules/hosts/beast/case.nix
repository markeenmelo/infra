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
            id = "gaming";
            linear = {
              sensor = "cpu";
              steps = [
                { "40" = "30%"; }
                { "60" = "60%"; }
                { "72" = "100%"; }
              ];
            };
          }
        ];
        fans =
          map
            (channel: {
              id = "fan${toString channel}";
              hwmon = {
                platform = "nct6798";
                rpmChannel = channel;
                pwmChannel = channel;
              };
              curve = "gaming";
              neverStop = true;
              minPwm = 96;
              startPwm = 120;
              maxPwm = 255;
              pwmMap.identity = { };
              setPwmToGetPwmMap.identity = { };
            })
            [
              1
              2
              3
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
