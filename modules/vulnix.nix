{
  flake.modules.nixos.vulnix =
    { config, pkgs, ... }:
    {
      systemd.timers.vulnix.timerConfig.OnActiveSec = "10min";
      preservation.preserveAt."/persist".directories = [
        {
          directory = "/var/cache/vulnix";
          mode = "0700";
        }
      ];
      systemd.services.vulnix = {
        description = "Scan the deployed system's runtime closure against NIST's CVE feeds";
        startAt = "Mon *-*-* 05:17:00";
        wants = [ "network-online.target" ];
        after = [ "network-online.target" ];
        path = [
          config.nix.package
          pkgs.curl
          pkgs.gzip
          pkgs.jaq
          pkgs.python3
          pkgs.vulnix
        ];
        serviceConfig = {
          Type = "oneshot";
          CacheDirectory = "vulnix";
          RuntimeDirectory = "vulnix";
          Nice = 19;
          IOSchedulingClass = "idle";
          PrivateTmp = true;
          ProtectHome = true;
          ProtectSystem = "strict";
          NoNewPrivileges = true;
          MemoryMax = "4G";
        };
        enableStrictShellChecks = true;
        script = ''
          set -o pipefail
          feeds=$CACHE_DIRECTORY/nvd
          mkdir -p "$feeds"
          # shortcut: vulnix reads only the last six yearly NVD feeds, so older CVEs never match; merge older years into the oldest served file if that coverage matters
          year=$(date -u +%Y)
          for feed in $(seq $((year - 5)) "$year"); do
            file=$feeds/nvdcve-2.0-$feed.json.gz
            curl -fsSL --retry 8 --retry-all-errors --retry-delay 30 --connect-timeout 30 \
              --speed-limit 1024 --speed-time 120 --max-time 900 \
              -o "$file.tmp" "https://nvd.nist.gov/feeds/json/cve/2.0/nvdcve-2.0-$feed.json.gz"
            gzip -t "$file.tmp"
            mv "$file.tmp" "$file"
          done
          od -An -N16 -tx1 /dev/urandom | tr -d ' \n' > "$feeds/run"
          python3 -m http.server 8765 --bind 127.0.0.1 --directory "$feeds" > /dev/null 2>&1 &
          server=$!
          trap 'kill "$server" 2> /dev/null || true' EXIT
          if [ "$(curl -fsS --retry 10 --retry-connrefused --retry-delay 1 http://127.0.0.1:8765/run)" != "$(cat "$feeds/run")" ]; then
            echo "vulnix: 127.0.0.1:8765 is not this run's feed server" >&2
            exit 1
          fi
          report=$RUNTIME_DIRECTORY/report.json
          rc=0
          vulnix --closure --json --cache-dir "$CACHE_DIRECTORY/db" --mirror http://127.0.0.1:8765/ \
            --whitelist ${../vulnix.toml} /run/current-system > "$report" || rc=$?
          if [ "$rc" -gt 2 ] || ! jaq -e 'type == "array"' "$report" > /dev/null; then
            echo "vulnix: scan failed (exit $rc)" >&2
            exit 1
          fi
          jaq -r -f ${pkgs.writeText "vulnix-findings.jq" ''map(select(.affected_by | length > 0) | {n: .name, s: ([.cvssv3_basescore as $s | .affected_by[] | $s[.] // 10] | max), c: (.affected_by | join(","))}) | sort_by(-.s)[] | "vulnix: finding package=\(.n) cvss=\(.s) cves=\(.c)"''} "$report"
          all=$(jaq '[.[] | select(.affected_by | length > 0)] | length' "$report")
          critical=$(jaq -f ${pkgs.writeText "vulnix-critical.jq" "[.[] | select(.affected_by | length > 0) | select([.cvssv3_basescore as $s | .affected_by[] | $s[.] // 10] | max >= 9)] | length"} "$report")
          echo "vulnix: report critical=$critical all=$all"
        '';
      };
    };
}
