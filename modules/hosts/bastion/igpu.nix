{
  fleet.hosts.bastion.module =
    {
      config,
      lib,
      pkgs,
      ...
    }:
    {
      systemd.services.igpu-metrics = {
        description = "Publish the iGPU's load by engine";
        wantedBy = [ "multi-user.target" ];
        unitConfig.RequiresMountsFor = [ config.fleet.metricsDir ];
        path = [
          pkgs.intel-gpu-tools
          pkgs.jq
        ];
        enableStrictShellChecks = true;
        serviceConfig = {
          Restart = "always";
          RestartSec = "10s";
          CapabilityBoundingSet = [ "CAP_PERFMON" ];
          NoNewPrivileges = true;
          PrivateNetwork = true;
          PrivateTmp = true;
          ProtectHome = true;
          ProtectSystem = "strict";
          ReadWritePaths = [ config.fleet.metricsDir ];
        };
        script = ''
          out=${config.fleet.metricsDir}/igpu.prom
          trap 'rm -f "$out"' EXIT
          while true; do
            sample=$(intel_gpu_top -J -s 55000 -n 2)
            jq -r '
              .[-1]
              | (.engines | to_entries[] | "igpu_engine_busy_percent{engine=\"\(.key)\"} \(.value.busy)"),
                (.frequency.actual // empty | "igpu_frequency_mhz \(.)"),
                (.power.GPU // empty | "igpu_power_watts \(.)")
            ' <<< "$sample" > "$out.tmp"
            mv "$out.tmp" "$out"
          done
        '';
      };
    };
}
