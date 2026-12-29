{
  fleet.hosts.bastion.module =
    {
      config,
      lib,
      pkgs,
      ...
    }:
    let
      systemctl = lib.getExe' config.systemd.package "systemctl";
      preference =
        policy: "/sys/devices/system/cpu/cpufreq/policy${toString policy}/energy_performance_preference";
    in
    {
      services.apcupsd = {
        enable = true;
        hooks = {
          onbattery = "${systemctl} start ups-power-saver";
          offbattery = "${systemctl} stop ups-power-saver";
        };
        configText = ''
          UPSNAME bastion
          UPSCABLE usb
          UPSTYPE usb
          DEVICE
          NISIP 127.0.0.1
          BATTERYLEVEL 50
          MINUTES 5
        '';
      };
      services.prometheus.exporters.apcupsd = {
        enable = true;
        listenAddress = "127.0.0.1";
        port = 19162;
        apcupsdAddress = "127.0.0.1:3551";
      };
      fleet.alerts."UPS on battery" = {
        expr = "apcupsd_battery_time_on_seconds";
        for = "1m";
        severity = "critical";
        summary = "{{ $labels.instance }} has been on UPS battery for over a minute";
      };
      fleet.scrapeTargets.apcupsd = config.services.prometheus.exporters.apcupsd.port;
      systemd.services = {
        apcupsd.serviceConfig = {
          Restart = "on-failure";
          RuntimeDirectoryPreserve = "yes";
        };
        ups-power-saver = {
          description = "Prefer low CPU power while on UPS battery";
          enableStrictShellChecks = true;
          serviceConfig = {
            Type = "oneshot";
            RemainAfterExit = true;
            RuntimeDirectory = "ups-power-saver";
            NoNewPrivileges = true;
            PrivateNetwork = true;
            ProtectHome = true;
            ProtectSystem = "strict";
          };
          script = ''
            cat ${preference 0} > "$RUNTIME_DIRECTORY/preference"
            for policy in ${preference "*"}; do
              echo power > "$policy"
            done
          '';
          preStop = ''
            for policy in ${preference "*"}; do
              cat "$RUNTIME_DIRECTORY/preference" > "$policy"
            done
          '';
        };
        apcupsd-killpower.after = [ "umount.target" ];
      };
    };
}
