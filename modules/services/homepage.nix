{ config, ... }:
let
  inherit (config.fleet) domain hosts operators;
  uid = 373;
  user = "homepage-dashboard";
  port = 8085;
  hostname = "start.${domain}";
  app = name: icon: { inherit name icon; };
  groups = {
    Media = {
      jellyfin = app "Jellyfin" "jellyfin.svg";
      seerr = app "Seerr" "seerr.svg";
      photos = app "Immich" "immich.svg";
      youtube = app "Invidious" "invidious.svg";
      aurral = app "Aurral" "aurral.svg";
      podcasts = app "MinusPod" "mdi-podcast";
      podsync = app "oPodSync" "mdi-sync";
    };
    Home = {
      home = app "Home Assistant" "home-assistant.svg";
      frigate = app "Frigate" "frigate-light.svg";
      cloud = app "OpenCloud" "mdi-cloud";
      recipes = app "Mealie" "mealie.svg";
      fitness = app "SparkyFitness" "mdi-dumbbell";
      budget = app "Actual" "actual-budget.svg";
      wallos = app "Wallos" "mdi-credit-card-outline";
    };
    Tools = {
      search = app "SearXNG" "searxng.svg";
      news = app "Miniflux" "miniflux-light.svg";
      git = app "Forgejo" "forgejo.svg";
      hermes = app "Hermes" "mdi-robot";
      jobops = app "JobOps" "mdi-briefcase";
      xuxulo = app "Xuxulo" "mdi-dice-d20";
    };
    System = {
      grafana = app "Grafana" "grafana.svg";
      ntfy = app "ntfy" "ntfy.svg";
      auth = app "Authelia" "authelia.svg";
      sonarr = app "Sonarr" "sonarr.svg";
      radarr = app "Radarr" "radarr.svg";
      prowlarr = app "Prowlarr" "prowlarr.svg";
      sabnzbd = app "SABnzbd" "sabnzbd.svg";
      slskd = app "slskd" "slskd.svg";
    };
  };
in
{
  flake.modules.nixos.homepage =
    { config, lib, ... }:
    let
      prometheus = "http://127.0.0.1:${toString config.fleet.scrapeTargets.prometheus}";
      served = removeAttrs config.fleet.web.apps [
        "start"
        "video"
      ];
      card = name: value: { ${name} = value; };
      link =
        subdomain:
        { name, icon }:
        card name {
          inherit icon;
          href = "https://${subdomain}.${domain}";
          siteMonitor = lib.mkIf (!served.${subdomain}.forwardAuth) "https://${subdomain}.${domain}";
        };
      links = apps: lib.mapAttrsToList link (lib.intersectAttrs served apps);
      unlisted = lib.mapAttrs (name: _: app (lib.toSentenceCase name) "mdi-application") (
        removeAttrs served (lib.concatMap lib.attrNames (lib.attrValues groups))
      );
      metrics =
        name: metrics:
        card name {
          widget = {
            type = "prometheusmetric";
            url = prometheus;
            refreshInterval = 60000;
            inherit metrics;
          };
        };
      metric = type: label: query: {
        inherit label query;
        format = { inherit type; };
      };
      percent = metric "percent";
      ago = label: query: {
        inherit label query;
        format = {
          type = "relativeDate";
          scale = 1000;
        };
      };
      usage = instance: [
        (percent "CPU" "100 * (1 - avg(rate(node_cpu_seconds_total{instance=\"${instance}\",mode=\"idle\"}[5m])))")
        (percent "Memory" "100 * (1 - node_memory_MemAvailable_bytes{instance=\"${instance}\"} / node_memory_MemTotal_bytes)")
        (percent "Fullest disk" "100 * max(1 - node_filesystem_avail_bytes{instance=\"${instance}\",fstype!~\"tmpfs|ramfs|squashfs|erofs|overlay|nsfs\"} / node_filesystem_size_bytes)")
      ];
      identifying =
        summary:
        lib.concatMapStrings (label: '', "${label}"'') (
          lib.filter (label: lib.hasInfix "$labels.${label} " summary) [
            "instance"
            "job"
            "probe"
            "name"
            "mountpoint"
            "device"
            "zpool"
            "backup"
          ]
        );
      problems = lib.concatStringsSep " or " (
        lib.mapAttrsToList
          (
            title: alert:
            ''label_join(label_replace((${alert.expr}) > ${toString alert.threshold}, "alert", "${title}", "", ""), "where", " "${identifying alert.summary})''
          )
          (
            lib.filterAttrs (
              _: alert: alert.datasource == "prometheus" && alert.severity != "info"
            ) config.fleet.alerts
          )
      );
    in
    {
      services.homepage-dashboard = {
        enable = true;
        listenPort = port;
        allowedHosts = hostname;
        settings = {
          title = "Fleet";
          headerStyle = "clean";
          cardStyle = "hairline";
          blockStyle = "refined";
          statusStyle = "dot";
          useEqualHeights = true;
          hideVersion = true;
          disableUpdateCheck = true;
          layout = [
            (card "Health" {
              style = "row";
              columns = 3;
            })
          ];
        };
        services = [
          (card "Health" [
            (card "Problems" {
              href = "https://grafana.${domain}/alerting/list";
              widget = {
                type = "customapi";
                url = "${prometheus}/api/v1/query?query=${lib.escapeURL problems}";
                refreshInterval = 60000;
                display = "dynamic-list";
                mappings = {
                  items = "data.result";
                  name = "metric.alert";
                  label = "metric.where";
                };
              };
            })
            (metrics "bastion" (
              usage "bastion"
              ++ [
                (lib.recursiveUpdate (metric "number" "CPU heat"
                  "node_thermal_zone_temp{instance=\"bastion\",type=\"x86_pkg_temp\"}"
                ) { format.suffix = "°C"; })
              ]
            ))
            (metrics "edge" (usage "edge"))
            (metrics "Backups" [
              (ago "USB" "restic_last_success_timestamp_seconds{backup=\"usb\"}")
              (ago "pCloud" "restic_last_success_timestamp_seconds{backup=\"pcloud\"}")
              (ago "Restore drill" "restic_last_success_timestamp_seconds{backup=\"drill-usb\"}")
            ])
            (metrics "Pools and power" [
              (metric "number" "Pools online" "sum(node_zfs_zpool_state{state=\"online\"})")
              (percent "UPS battery" "apcupsd_battery_charge_percent")
              (percent "UPS load" "apcupsd_ups_load_percent")
              (metric "duration" "UPS runtime" "apcupsd_battery_time_left_seconds")
            ])
          ])
        ]
        ++ lib.mapAttrsToList (name: apps: card name (links apps)) groups
        ++ lib.optional (unlisted != { }) (card "Other" (links unlisted));
      };
      systemd.services.homepage-dashboard.environment.HOSTNAME = "127.0.0.1";
      users.users.${user} = {
        isSystemUser = true;
        group = user;
        inherit uid;
      };
      users.groups.${user}.gid = uid;
      fleet = {
        loopbackGuards.prometheus.users = [ user ];
        web.apps.start = {
          inherit port;
          forwardAuth = true;
        };
      };
      services.authelia.instances.main.settings.access_control.rules = [
        {
          domain = [ hostname ];
          networks = map (name: "${hosts.${name}.tailnetAddress}/32") operators;
          policy = "bypass";
        }
        {
          domain = [ hostname ];
          subject = [ "user:marcos" ];
          policy = "two_factor";
        }
      ];
    };

  flake.modules.homeManager.desktop =
    { lib, osConfig, ... }:
    {
      programs.zen-browser.policies = lib.mkIf (lib.elem osConfig.networking.hostName operators) {
        Homepage.URL = "https://${hostname}";
      };
    };
}
