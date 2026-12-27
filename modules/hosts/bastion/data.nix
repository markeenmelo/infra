{
  fleet.hosts.bastion.module =
    {
      config,
      lib,
      pkgs,
      ...
    }:
    let
      serials = map (id: lib.last (lib.splitString "_" id)) (lib.attrValues (import ./_disks.nix));
      datasets = {
        "/srv" = "apps/srv";
        "/srv/postgresql" = "apps/postgresql";
        "/srv/forgejo" = "apps/forgejo";
        "/srv/forgejo/repositories" = "tank/forgejo";
        "/srv/minecraft" = "apps/minecraft";
        "/srv/nixflix-state" = "apps/nixflix";
        "/srv/immich" = "tank/immich";
        "/srv/immich/library/thumbs" = "apps/immich-thumbs";
        "/srv/opencloud" = "tank/opencloud";
        "/srv/media" = "tank/media";
        "/var/lib/frigate" = "scratch/frigate";
        "/var/cache/lancache" = "tank/lancache";
        "/var/lib/microvms" = "apps/agents";
        "/var/cache/garage/data" = "scratch/garage";
        "/var/cache/garage/meta" = "apps/garage";
      };
      thumbs = datasets."/srv/immich/library/thumbs";
      pools = lib.unique (
        map (dataset: lib.head (lib.splitString "/" dataset)) (lib.attrValues datasets)
      );
      zfs = "$zfs";
      zpool = "$zpool";
      bounded = "${lib.getExe' pkgs.coreutils "timeout"} -k 5 60";
      keptDays = 14;
      snapshots = hourly: monthly: {
        inherit hourly monthly;
        daily = 14;
      };
    in
    {
      system.activationScripts.deploy-snapshot.text = ''
        if [ -e /run/current-system ] && [ "$(readlink /run/current-system)" != "$systemConfig" ]; then
          now=$(date +%s)
          zfs=${lib.getExe' config.boot.zfs.package "zfs"} zpool=${lib.getExe' config.boot.zfs.package "zpool"}
          if [ -x /run/booted-system/sw/bin/zfs ]; then zfs=/run/booted-system/sw/bin/zfs zpool=/run/booted-system/sw/bin/zpool; fi
          ${lib.concatStrings (
            lib.mapAttrsToList
              (pool: members: ''
                if ${bounded} ${zpool} list -H -o health ${pool} | grep -qx 'ONLINE\|DEGRADED'; then
                  ${bounded} ${zfs} snapshot ${
                    lib.concatMapStringsSep " " (dataset: "${dataset}@deploy-$now") members
                  } || echo "deploy-snapshot: no snapshot of ${pool} before this switch" >&2
                  ${bounded} ${zfs} list -H -p -t snapshot -o name,creation -r ${pool} | while read -r name created; do
                    case "$name" in *@deploy-*) if [ "$created" -lt $((now - ${toString keptDays} * 86400)) ] 2>/dev/null; then ${bounded} ${zfs} destroy "$name" || true; fi ;; esac
                  done
                else
                  echo "deploy-snapshot: ${pool} is neither online nor degraded, no snapshot before this switch" >&2
                fi
              '')
              (
                lib.groupBy (dataset: lib.head (lib.splitString "/" dataset)) (
                  lib.attrNames config.services.sanoid.datasets
                )
              )
          )}
        fi
      '';
      fleet.carry = [ "zfs" ];
      fleet.alerts = {
        "ZFS pool not online" = {
          expr = "sum by (zpool, instance) (node_zfs_zpool_state{state!=\"online\"})";
          for = "5m";
          severity = "critical";
          summary = "ZFS pool {{ $labels.zpool }} on {{ $labels.instance }} is not online";
        };
        "ZFS data errors" = {
          datasource = "loki";
          expr = "sum by (pool, class) (count_over_time({host=\"${config.networking.hostName}\", syslog_identifier=\"zed\"} |~ `class=(checksum|io|data) ` | regexp `class=(?P<class>\\S+) pool='(?P<pool>[^']*)'` [10m]))";
          for = "0s";
          severity = "critical";
          summary = "ZFS reported {{ $labels.class }} errors on pool {{ $labels.pool }}; `zpool status -v` shows the failing device and any damaged files, which the backups can no longer read: restore those from a snapshot older than the error";
        };
        "Immich thumbnails almost full" = {
          expr = "zfs_dataset_used_bytes{name=\"${thumbs}\"} / (zfs_dataset_used_bytes + zfs_dataset_available_bytes) or absent(zfs_dataset_used_bytes{name=\"${thumbs}\"})";
          threshold = 0.85;
          summary = "{{ $labels.name }} is over 85% full, or the ZFS exporter no longer reports it; when it is full Immich cannot save new thumbnails";
        };
      };
      fleet.scrapeTargets.zfs = config.services.prometheus.exporters.zfs.port;
      networking.hostId = "ebbb349e";
      boot = {
        zfs.forceImportRoot = false;
        kernelParams = [ "zfs.zfs_arc_max=${toString (24 * 1024 * 1024 * 1024)}" ];
      };
      fileSystems = lib.mkMerge [
        (lib.mapAttrs (mount: device: {
          inherit device;
          fsType = "zfs";
          options = [
            "nofail"
            "nosuid"
            "nodev"
          ]
          ++ lib.optional (mount == "/srv/media") "noexec";
        }) datasets)
        {
          "/mnt/backup" = {
            # the USB backup disk's ext4 filesystem, recorded by the old generation
            device = "/dev/disk/by-uuid/299d5130-226c-4d2f-b677-d4613da171db";
            fsType = "ext4";
            options = [
              "nofail"
              "nosuid"
              "nodev"
              "noexec"
              "x-systemd.automount"
              "x-systemd.idle-timeout=30min"
              "x-systemd.device-timeout=5s"
              "x-systemd.mount-timeout=30s"
            ];
          };
        }
      ];
      systemd = {
        tmpfiles.rules = [
          "d /persist/zfs 0700 root root -"
          "z /persist/zfs/*.key 0400 root root -"
        ];
        services = lib.genAttrs (map (pool: "zfs-import-${pool}") pools) (_: {
          restartIfChanged = false;
        });
        timers.sanoid.timerConfig.Persistent = true;
      };
      services = {
        udev.extraRules = ''
          ACTION=="add", SUBSYSTEM=="block", KERNEL=="sd[a-z]", ENV{ID_SERIAL_SHORT}=="${lib.concatStringsSep "|" serials}", RUN+="${lib.getExe pkgs.hdparm} -S 242 /dev/%k"
        '';
        zfs.autoScrub.enable = true;
        prometheus.exporters.zfs = {
          enable = true;
          listenAddress = "127.0.0.1";
          port = 19134;
          pools = [ (lib.head (lib.splitString "/" thumbs)) ];
        };
        sanoid = {
          enable = true;
          datasets = lib.mkMerge [
            (lib.genAttrs [
              "apps/srv"
              "apps/postgresql"
              "apps/nixflix"
              "apps/forgejo"
              "apps/minecraft"
            ] (_: snapshots 24 3))
            (lib.genAttrs [ "tank/immich" "tank/opencloud" "tank/forgejo" ] (_: snapshots 0 3))
          ];
        };
      };
    };
}
