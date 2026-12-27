{
  flake.modules.nixos.backups =
    {
      config,
      lib,
      pkgs,
      ...
    }:
    let
      repo = jobs.usb.repository;
      jobs = {
        usb = {
          repository = "/mnt/backup/restic";
          at = "02:30";
          mounts = [ "/mnt/backup" ];
          rcloneConfigFile = null;
          checkOpts = [ ];
        };
        pcloud = {
          repository = "rclone:pcloud:bastion/restic";
          at = "04:00";
          mounts = [ ];
          rcloneConfigFile = config.sops.secrets.backups-rclone-pcloud.path;
          checkOpts = [ "--read-data-subset=1%" ];
        };
      };
      snapOf = name: "restic-${name}";
      roots = [
        "/srv"
        "/srv/immich"
        "/srv/opencloud"
        "/srv/nixflix-state"
        "/srv/forgejo"
        "/srv/forgejo/repositories"
        "/srv/minecraft"
        config.microvm.stateDir
      ];
      datasets = map (root: config.fileSystems.${root}.device) roots;
      inSnapshot =
        name: root: path:
        "${root}/.zfs/snapshot/${snapOf name}${lib.removePrefix root path}";
      success =
        name:
        pkgs.writeShellScript "restic-${name}-success" ''
          printf 'restic_last_success_timestamp_seconds{backup="${name}"} %s\n' "$(${lib.getExe' pkgs.coreutils "date"} +%s)" \
            > ${config.fleet.metricsDir}/restic-${name}.prom.tmp
          ${lib.getExe' pkgs.coreutils "mv"} ${config.fleet.metricsDir}/restic-${name}.prom.tmp ${config.fleet.metricsDir}/restic-${name}.prom
        '';
      recorded = lib.attrNames jobs ++ [
        "drill-usb"
        "drill-postgresql"
      ];
      dumps = config.services.postgresqlBackup;
      dumpDir = dumps.location;
      databases = lib.subtractLists [
        "sonarr-logs"
        "radarr-logs"
        "prowlarr-logs"
        "niks3"
      ] config.services.postgresql.ensureDatabases;
      persisted =
        name:
        map (path: "/persist/.${snapOf name}${path}") (
          map (path: "/${path}") config.fleet.carry
          ++ [
            "/var/log"
            "/var/cache"
            "/etc/machine-id"
            "/var/lib/systemd/random-seed"
            "/var/lib/prometheus2"
            "/var/lib/loki"
            "/var/lib/alloy"
            "/home/*/.ssh"
            "/home/*/.config/sops"
            "/home/*/.cache"
          ]
        );
      release = name: ''
        for dataset in ${lib.escapeShellArgs datasets}; do
          zfs destroy "$dataset@${snapOf name}" 2>/dev/null || true
        done
        if [ -d /persist/.${snapOf name} ]; then btrfs subvolume delete /persist/.${snapOf name}; fi
      '';
      restic = lib.getExe pkgs.restic;
      fetchDumps = pkgs.writeShellApplication {
        name = "restic-drill-postgresql-fetch";
        runtimeInputs = [ pkgs.gnugrep ];
        text = ''
          for db in ${lib.escapeShellArgs databases}; do
            dump=${inSnapshot "usb" "/srv" dumpDir}/$db
            if ! ${restic} --no-cache --no-lock ls latest "$dump.sql.gz" 2> /dev/null | grep -cxF "$dump.sql.gz" > /dev/null; then
              echo "The latest snapshot has no fresh $dump.sql.gz; testing the previous one."
              dump=$dump.prev
            fi
            ${restic} --no-cache --no-lock dump latest "$dump.sql.gz" > "/var/tmp/$db.sql.gz"
          done
        '';
      };
    in
    {
      sops.secrets = {
        backups-restic-password.key = "backups/restic-password";
        backups-rclone-pcloud.key = "backups/rclone-pcloud";
      };
      assertions =
        map
          (
            path:
            let
              mount = lib.last (
                lib.sort (a: b: lib.stringLength a < lib.stringLength b) (
                  lib.filter (m: path == m || lib.hasPrefix "${m}/" path) (lib.attrNames config.fileSystems)
                )
              );
            in
            {
              assertion = lib.elem mount (lib.tail roots);
              message = "${path} holds household data on ${mount}, which is not a backup root.";
            }
          )
          [
            config.services.immich.mediaLocation
            config.services.opencloud.stateDir
            config.services.forgejo.stateDir
            config.services.forgejo.repositoryRoot
          ];

      services.postgresqlBackup = {
        enable = true;
        inherit databases;
        location = "/srv/backups/postgresql";
        startAt = [ ];
        pgdumpOptions = "--no-owner --no-privileges --lock-wait-timeout=5min";
      };

      services.restic.backups = lib.mapAttrs (name: job: {
        inherit (job) repository rcloneConfigFile checkOpts;
        passwordFile = config.sops.secrets.backups-restic-password.path;
        timerConfig = {
          OnCalendar = job.at;
          Persistent = true;
        };
        paths = [ "/persist/.${snapOf name}" ] ++ map (root: inSnapshot name root root) roots;
        exclude = [
          (inSnapshot name "/srv/immich" "/srv/immich/library/thumbs")
          (inSnapshot name "/srv/immich" "/srv/immich/library/encoded-video")
          (inSnapshot name "/srv" "/srv/minuspod/podcasts/*/episodes")
          (inSnapshot name "/srv" "/srv/minuspod/.cache")
          (inSnapshot name config.microvm.stateDir "${config.microvm.stateDir}/agents")
        ]
        ++ persisted name;
        extraBackupArgs = [ "--retry-lock 30m" ];
        pruneOpts = [
          "--retry-lock 30m"
          "--group-by host"
          "--keep-daily 7"
          "--keep-weekly 4"
          "--keep-monthly 6"
        ];
        backupPrepareCommand = ''
          set -euo pipefail
          ${release name}
          for db in ${lib.escapeShellArgs databases}; do
            systemctl start "postgresqlBackup-$db.service" || echo "Dump of $db failed; backing up the last good one."
          done
          for dataset in ${lib.escapeShellArgs datasets}; do
            zfs snapshot "$dataset@${snapOf name}"
          done
          btrfs subvolume snapshot -r /persist /persist/.${snapOf name}
        '';
        backupCleanupCommand = release name;
      }) jobs;

      systemd = {
        services = lib.mkMerge [
          (lib.mapAttrs' (
            name: job:
            lib.nameValuePair "restic-backups-${name}" {
              path = [
                config.boot.zfs.package
                pkgs.btrfs-progs
              ];
              unitConfig.RequiresMountsFor = roots ++ job.mounts;
              serviceConfig = {
                PrivateNetwork = job.rcloneConfigFile == null;
                ExecStartPost = success name;
              };
            }
          ) jobs)
          {
            restic-backups-pcloud.after = [ "restic-backups-usb.service" ];
            restic-drill-usb = {
              description = "Read a twelfth of the USB backup";
              after = [ "restic-backups-usb.service" ];
              unitConfig.RequiresMountsFor = jobs.usb.mounts;
              startAt = "*-*-15 12:00";
              enableStrictShellChecks = true;
              environment = {
                RESTIC_REPOSITORY = repo;
                RESTIC_PASSWORD_FILE = config.sops.secrets.backups-restic-password.path;
              };
              serviceConfig = {
                Type = "oneshot";
                PrivateNetwork = true;
                ExecStartPost = success "drill-usb";
                CacheDirectory = "restic-drill-usb";
                Environment = "RESTIC_CACHE_DIR=%C/restic-drill-usb";
                TimeoutStartSec = "12h";
              };
              script = ''
                ${restic} check --retry-lock 30m --read-data-subset="$(date +%-m)/12"
              '';
            };
            restic-drill-postgresql = {
              description = "Load the USB backup's latest database dumps into a temporary PostgreSQL";
              after = [ "restic-backups-usb.service" ];
              unitConfig.RequiresMountsFor = jobs.usb.mounts;
              startAt = "*-*-16 12:00";
              enableStrictShellChecks = true;
              environment = {
                RESTIC_REPOSITORY = repo;
                RESTIC_PASSWORD_FILE = config.sops.secrets.backups-restic-password.path;
                PGDATA = "/var/tmp/data";
                PGHOST = "/var/tmp";
                PGUSER = "postgres";
              };
              serviceConfig = {
                Type = "oneshot";
                DynamicUser = true;
                PrivateTmp = true;
                PrivateNetwork = true;
                InaccessiblePaths = [
                  "-/run/postgresql"
                  config.services.postgresql.dataDir
                ];
                ExecStartPre = "!${lib.getExe fetchDumps}";
                ExecStartPost = "+${success "drill-postgresql"}";
                TimeoutStartSec = "2h";
              };
              path = [
                config.services.postgresql.finalPackage
                pkgs.gzip
                pkgs.gnugrep
              ];
              script = ''
                set -o pipefail
                initdb --auth=trust --encoding=UTF8 --locale=C.UTF-8 --no-sync --username="$PGUSER" > /dev/null
                trap 'pg_ctl --silent --mode=immediate stop' EXIT
                pg_ctl --silent --wait --log=/var/tmp/log --options=${
                  lib.escapeShellArg (
                    "-c listen_addresses= -c unix_socket_directories=/var/tmp -c fsync=off -c shared_preload_libraries="
                    + toString config.services.postgresql.settings.shared_preload_libraries
                  )
                } start || { cat /var/tmp/log; exit 1; }
                for db in ${lib.escapeShellArgs databases}; do
                  gzip -dc "/var/tmp/$db.sql.gz" | tail -n 20 | grep -q 'PostgreSQL database dump complete' ||
                    { echo "$db: the dump is cut short" >&2; exit 1; }
                  createdb "$db"
                  gzip -dc "/var/tmp/$db.sql.gz" | psql --no-psqlrc --quiet --set=ON_ERROR_STOP=1 --dbname="$db" > /dev/null
                  psql --no-psqlrc --quiet --command=ANALYZE --dbname="$db"
                  rows=$(psql --no-psqlrc --tuples-only --no-align --dbname="$db" --command="
                    SELECT coalesce(sum(reltuples) FILTER (WHERE reltuples > 0), 0)::bigint FROM pg_class
                    WHERE relkind = 'r' AND relnamespace::regnamespace::text NOT IN ('pg_catalog', 'information_schema')")
                  echo "$db: about $rows rows restored"
                  [ "$rows" -gt 0 ]
                done
              '';
            };
            restic-success-seed = {
              description = "Start each restic job's success clock and drop those of removed jobs";
              wantedBy = [ "multi-user.target" ];
              after = [ "systemd-tmpfiles-setup.service" ];
              unitConfig.RequiresMountsFor = [ config.fleet.metricsDir ];
              restartTriggers = [ (lib.concatStringsSep " " recorded) ];
              enableStrictShellChecks = true;
              serviceConfig = {
                Type = "oneshot";
                RemainAfterExit = true;
              };
              script = ''
                cd ${config.fleet.metricsDir}
                for file in restic-*.prom; do
                  [ -e "$file" ] || continue
                  case "$file" in
                    ${lib.concatMapStringsSep "|" (name: "restic-${name}.prom") recorded}) ;;
                    *) rm -- "$file" ;;
                  esac
                done
                for name in ${lib.escapeShellArgs recorded}; do
                  [ -e "restic-$name.prom" ] ||
                    printf 'restic_last_success_timestamp_seconds{backup="%s"} %s\n' "$name" "$(date +%s)" > "restic-$name.prom"
                done
              '';
            };
          }
          (lib.genAttrs (map (db: "postgresqlBackup-${db}") databases) (_: {
            unitConfig.RequiresMountsFor = [
              "/srv"
              config.services.postgresql.dataDir
            ];
          }))
        ];
        timers = lib.genAttrs [ "restic-drill-usb" "restic-drill-postgresql" ] (_: {
          timerConfig = {
            RandomizedDelaySec = "2h";
            Persistent = true;
          };
        });
      };

      fleet.alerts = {
        "Backup stale" = {
          expr = "time() - restic_last_success_timestamp_seconds{backup!~\"drill-.*\"}";
          threshold = 30 * 3600;
          summary = "The {{ $labels.backup }} backup on {{ $labels.instance }} has not succeeded for over 30 hours";
        };
        "Restore drill stale" = {
          expr = "time() - restic_last_success_timestamp_seconds{backup=~\"drill-.*\"}";
          threshold = 40 * 86400;
          summary = "The monthly {{ $labels.backup }} on {{ $labels.instance }} has not succeeded for over 40 days";
        };
      };
      preservation.preserveAt."/persist".directories =
        map
          (directory: {
            inherit directory;
            mode = "0700";
          })
          (
            map (name: "/var/cache/restic-backups-${name}") (lib.attrNames jobs)
            ++ [ "/var/cache/restic-drill-usb" ]
          );
    };
}
