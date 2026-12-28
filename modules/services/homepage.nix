{ config, inputs, ... }:
let
  inherit (config.fleet)
    domain
    hosts
    operators
    phoneAddresses
    ;
  uid = 373;
  user = "homepage-dashboard";
  port = 8085;
  hostname = "start.${domain}";
  search = "https://search.${domain}/search?q=";
  app = name: icon: { inherit name icon; };
  live = name: icon: widget: { inherit name icon widget; };
  groups = {
    Now = {
      jellyfin = live "Jellyfin" "jellyfin.svg" {
        version = 2;
        enableUser = true;
        showEpisodeNumber = true;
      };
      frigate = live "Frigate" "frigate-light.svg" {
        enableRecentEvents = true;
      };
    };
    Downloads = {
      sabnzbd = live "SABnzbd" "sabnzbd.svg" { };
      seerr = live "Seerr" "seerr.svg" { };
      sonarr = live "Sonarr" "sonarr.svg" { enableQueue = true; };
      radarr = live "Radarr" "radarr.svg" { enableQueue = true; };
      aurral = live "Aurral" "aurral.svg" {
        type = "customapi";
        url = "https://aurral.${domain}/api/requests/page?view=queue&limit=5";
        headers.X-Api-Key = "{{HOMEPAGE_VAR_AURRAL}}";
        refreshInterval = 30000;
        display = "dynamic-list";
        mappings = {
          items = "items";
          name = "title";
          label = "statusLabel";
        };
      };
    };
    Media = {
      photos = app "Immich" "immich.svg";
      youtube = app "Invidious" "invidious.svg";
      podcasts = app "MinusPod" "sh-minuspod.svg";
      podsync = app "oPodSync" "/images/opodsync.svg";
    };
    Home = {
      home = app "Home Assistant" "home-assistant.svg";
      cloud = app "OpenCloud" "sh-opencloud.svg";
      recipes = app "Mealie" "mealie.svg";
      fitness = app "SparkyFitness" "sparky-fitness.png";
    };
    Tools = {
      search = app "SearXNG" "searxng.svg";
      news = app "Miniflux" "miniflux-light.svg";
      budget = app "Actual" "actual-budget.svg";
      wallos = app "Wallos" "sh-wallos.svg";
      hermes = app "Hermes" "sh-hermes-agent-light.svg";
      jobops = app "JobOps" "/images/jobops.png";
      xuxulo = app "Xuxulo" "mdi-dice-d20";
    };
    System = {
      prowlarr = live "Prowlarr" "prowlarr.svg" { };
      slskd = live "slskd" "slskd.svg" { };
      grafana = app "Grafana" "grafana.svg";
      git = app "Forgejo" "forgejo.svg";
      ntfy = {
        name = "ntfy";
        icon = "ntfy.svg";
        path = "/alerts";
        widget = {
          topic = "alerts";
          fields = [
            "title"
            "message"
            "lastReceived"
          ];
        };
      };
      auth = app "Authelia" "authelia.svg";
      people = app "People" "sh-lldap-light.svg";
    };
  };
  manage = {
    "Paseo agents" = app config.fleet.paseoUrl "/images/paseo.svg";
    "Pull requests" = app "https://git.${domain}/marcos/infra/pulls" "forgejo.svg";
    "CI runs" = app "https://git.${domain}/marcos/infra/actions" "mdi-play-circle-outline";
    "Alert rules" = app "https://grafana.${domain}/alerting/list" "mdi-bell-outline";
    "Silence an alert" = app "https://grafana.${domain}/alerting/silences" "mdi-bell-off-outline";
    "Logs" = app "https://grafana.${domain}/explore" "mdi-text-search";
    "Media requests" = app "https://seerr.${domain}/requests" "seerr.svg";
    "Series queue" = app "https://sonarr.${domain}/activity/queue" "sonarr.svg";
    "Movie queue" = app "https://radarr.${domain}/activity/queue" "radarr.svg";
    "Jellyfin settings" = app "https://jellyfin.${domain}/web/#/dashboard" "jellyfin.svg";
    "Home Assistant settings" = app "https://home.${domain}/config" "home-assistant.svg";
    "Tailscale machines" = app "https://login.tailscale.com/admin/machines" "tailscale-light.svg";
    "UniFi gateway" = app "https://${hosts.bastion.lan.gateway}" "unifi.svg";
  };
in
{
  flake.modules.nixos.homepage =
    {
      config,
      lib,
      pkgs,
      ...
    }:
    let
      prometheus = "http://127.0.0.1:${toString config.fleet.scrapeTargets.prometheus}";
      served = removeAttrs config.fleet.web.apps [
        "start"
        "video"
      ];
      keys = lib.mapAttrs (_: name: config.sops.placeholder.${name}) {
        aurral = "arr-aurral-api-key";
        college = "hermes-blackboard-ical-url";
        family = "homepage-family-ical-url";
        personal = "homepage-personal-ical-url";
        jellyfin = "jellyfin-api-key";
        prowlarr = "arr-prowlarr-api-key";
        radarr = "arr-radarr-api-key";
        sabnzbd = "arr-sabnzbd-api-key";
        seerr = "arr-seerr-api-key";
        slskd = "arr-slskd-api-key";
        sonarr = "arr-sonarr-api-key";
      };
      variable = subdomain: "HOMEPAGE_VAR_${lib.toUpper subdomain}";
      card = name: value: { ${name} = value; };
      link =
        subdomain:
        {
          name,
          icon,
          path ? "",
          widget ? null,
        }:
        let
          inherit (served.${subdomain}) address forwardAuth port;
        in
        card name {
          inherit icon;
          href = "https://${subdomain}.${domain}${path}";
          siteMonitor = lib.mkIf (!forwardAuth) "https://${subdomain}.${domain}";
          widget = lib.mkIf (widget != null) (
            lib.mkMerge [
              {
                type = lib.mkDefault subdomain;
                url = lib.mkDefault (
                  if forwardAuth then "http://${address}:${toString port}" else "https://${subdomain}.${domain}"
                );
                key = lib.mkIf (keys ? ${subdomain}) "{{${variable subdomain}}}";
              }
              widget
            ]
          );
        };
      links = apps: lib.mapAttrsToList link (lib.intersectAttrs served apps);
      group = name: card name (links groups.${name});
      unlisted = lib.mapAttrs (name: _: app (lib.toSentenceCase name) "mdi-application") (
        removeAttrs served (lib.concatMap lib.attrNames (lib.attrValues groups))
      );
      board = uid: query: "https://grafana.${domain}/d/${uid}?${query}";
      node =
        host: board "rYdddlPWk" "var-job=node&var-nodename=${host}&var-node=${host}&from=now-24h&to=now";
      metrics =
        name: href: metrics:
        card name {
          inherit href;
          widget = {
            type = "prometheusmetric";
            url = prometheus;
            refreshInterval = 60000;
            metrics = map (metric: removeAttrs metric [ "highlight" ]) metrics;
            highlight = lib.listToAttrs (
              map (metric: lib.nameValuePair metric.label metric.highlight) (
                lib.filter (metric: metric ? highlight) metrics
              )
            );
          };
        };
      metric = type: label: query: {
        inherit label query;
        format = { inherit type; };
      };
      over = warn: danger: {
        numeric = [
          {
            level = "danger";
            when = "gte";
            value = danger;
          }
          {
            level = "warn";
            when = "gte";
            value = warn;
          }
        ];
      };
      percent =
        warn: danger: label: query:
        lib.mergeAttrsList [
          (metric "percent" label query)
          { highlight = over warn danger; }
        ];
      age = suffix: seconds: late: label: backup: {
        inherit label;
        query = "floor((time() - restic_last_success_timestamp_seconds{backup=\"${backup}\"}) / ${toString seconds})";
        format = {
          type = "number";
          inherit suffix;
        };
        highlight = over late late;
      };
      usage = instance: [
        (percent 75 90 "CPU"
          "100 * (1 - avg(rate(node_cpu_seconds_total{instance=\"${instance}\",mode=\"idle\"}[5m])))"
        )
        (percent 80 90 "Memory"
          "100 * (1 - node_memory_MemAvailable_bytes{instance=\"${instance}\"} / node_memory_MemTotal_bytes)"
        )
        (percent 75 85 "Fullest disk"
          "100 * max(1 - node_filesystem_avail_bytes{instance=\"${instance}\",fstype!~\"tmpfs|ramfs|squashfs|erofs|overlay|nsfs\"} / node_filesystem_size_bytes)"
        )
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
      row = tab: columns: {
        inherit tab columns;
        style = "row";
      };
      images = pkgs.runCommand "homepage-images" { } ''
        install -D -m 0444 ${../../assets/wallpaper.jpg} $out/wallpaper.jpg
        install -m 0444 ${inputs.opodsync}/server/icon.svg $out/opodsync.svg
        install -m 0444 ${inputs.job-ops}/orchestrator/public/favicon.png $out/jobops.png
        install -m 0444 ${inputs.paseo}/packages/app/assets/images/favicon-dark.svg $out/paseo.svg
      '';
    in
    {
      sops.secrets = lib.mapAttrs' (name: key: lib.nameValuePair "homepage-${name}" { inherit key; }) {
        family-ical-url = "homepage/family-ical-url";
        personal-ical-url = "homepage/personal-ical-url";
      };
      sops.templates."homepage.env" = {
        content = lib.concatStrings (
          lib.mapAttrsToList (subdomain: key: "${variable subdomain}='${key}'\n") keys
        );
        restartUnits = [ "homepage-dashboard.service" ];
      };
      services.homepage-dashboard = {
        enable = true;
        listenPort = port;
        allowedHosts = hostname;
        environmentFiles = [ config.sops.templates."homepage.env".path ];
        customCSS = builtins.readFile ../../assets/homepage.css;
        settings = {
          title = "Fleet";
          theme = "dark";
          color = "zinc";
          background = "/images/wallpaper.jpg";
          cardBlur = "xl";
          cardStyle = "hairline";
          blockStyle = "refined";
          headerStyle = "clean";
          statusStyle = "dot";
          iconStyle = "theme";
          fullWidth = true;
          useEqualHeights = true;
          hideVersion = true;
          disableUpdateCheck = true;
          layout = [
            (card "Health" (row "Today" 5))
            (card "Now" (row "Today" 2))
            (card "Media" (row "Today" 4))
            (card "Home" (row "Today" 4))
            (card "Tools" (row "Today" 7))
            (card "Downloads" (row "Media" 3))
            (card "System" (row "Manage" 3))
            (card "Shortcuts" (row "Manage" 4))
          ];
        };
        widgets = [
          {
            datetime = {
              text_size = "3xl";
              format = {
                hour = "2-digit";
                minute = "2-digit";
                hourCycle = "h23";
              };
            };
          }
          {
            datetime = {
              text_size = "md";
              format = {
                weekday = "long";
                day = "numeric";
                month = "long";
              };
            };
          }
          {
            openmeteo = {
              label = "Toronto";
              latitude = 43.65;
              longitude = -79.38;
              timezone = config.time.timeZone;
              units = "metric";
              cache = 15;
              format.maximumFractionDigits = 0;
            };
          }
          {
            search = {
              provider = "custom";
              url = search;
              target = "_self";
            };
          }
        ];
        bookmarks = [
          (card "Shortcuts" (
            lib.mapAttrsToList (
              title:
              { name, icon }:
              card title [
                {
                  inherit icon;
                  href = name;
                  description = "";
                }
              ]
            ) manage
          ))
        ];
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
            (metrics "bastion" (node "bastion") (
              usage "bastion"
              ++ [
                {
                  label = "Heat";
                  query = "node_thermal_zone_temp{instance=\"bastion\",type=\"x86_pkg_temp\"}";
                  format = {
                    type = "number";
                    suffix = "°C";
                  };
                  highlight = over 80 95;
                }
              ]
            ))
            (metrics "edge" (node "edge") (usage "edge"))
            (metrics "Backups" "https://grafana.${domain}/alerting/list" [
              (age " h" 3600 30 "USB" "usb")
              (age " h" 3600 30 "pCloud" "pcloud")
              (age " days" 86400 40 "USB drill" "drill-usb")
              (age " days" 86400 40 "Dump drill" "drill-postgresql")
            ])
            (metrics "Pools and power" (board "FBsdas" "from=now-24h&to=now") [
              (lib.mergeAttrsList [
                (metric "number" "Bad pools" "sum(node_zfs_zpool_state{state!=\"online\"})")
                { highlight = over 1 1; }
              ])
              {
                label = "UPS load";
                query = "apcupsd_ups_load_percent / 100 * apcupsd_nominal_power_watts";
                format = {
                  type = "number";
                  suffix = " W";
                };
                highlight = over 630 810;
              }
              (metric "duration" "UPS runtime" "apcupsd_battery_time_left_seconds")
            ])
          ])
          (card "Now" (
            links groups.Now
            ++ [
              (card "Agenda" {
                icon = "mdi-calendar-account";
                widget = {
                  type = "calendar";
                  view = "agenda";
                  maxEvents = 8;
                  showTime = true;
                  timezone = config.time.timeZone;
                  integrations =
                    lib.mapAttrsToList
                      (secret: calendar: {
                        type = "ical";
                        inherit (calendar) name color;
                        url = "{{${variable secret}}}";
                      })
                      {
                        college = {
                          name = "Seneca";
                          color = "red";
                        };
                        family = {
                          name = "Family";
                          color = "green";
                        };
                        personal = {
                          name = "Personal";
                          color = "blue";
                        };
                      };
                };
              })
              (card "Hacker News" {
                icon = "hacker-news.svg";
                href = "https://news.${domain}";
                widget = {
                  type = "feed";
                  url = "https://hnrss.org/frontpage?points=200";
                  images = false;
                };
              })
            ]
          ))
          (group "Media")
          (card "Downloads" (
            links groups.Downloads
            ++ [
              (card "Upcoming" {
                icon = "mdi-calendar";
                widget = {
                  type = "calendar";
                  view = "agenda";
                  maxEvents = 6;
                  showTime = true;
                  timezone = config.time.timeZone;
                  integrations =
                    map
                      (name: {
                        type = name;
                        service_group = "Downloads";
                        service_name = groups.Downloads.${name}.name;
                        baseUrl = "https://${name}.${domain}";
                      })
                      [
                        "sonarr"
                        "radarr"
                      ];
                };
              })
            ]
          ))
          (group "Home")
          (group "Tools")
          (group "System")
        ]
        ++ lib.optional (unlisted != { }) (card "Other" (links unlisted));
      };
      systemd.services.homepage-dashboard = {
        environment.HOSTNAME = "127.0.0.1";
        serviceConfig = {
          BindReadOnlyPaths = [
            "${images}:${config.services.homepage-dashboard.package}/share/homepage/public/images"
          ];
          LogFilterPatterns = "~Error calling https?://(?!127[.]|(${
            lib.replaceStrings [ "." ] [ "[.]" ] (
              lib.concatStringsSep "|" (
                [ "[a-z]+.${domain}" ] ++ lib.unique (lib.mapAttrsToList (_: app: app.address) served)
              )
            )
          })[:/])";
        };
      };
      users.users.${user} = {
        isSystemUser = true;
        group = user;
        inherit uid;
      };
      users.groups.${user}.gid = uid;
      fleet = {
        loopbackGuards.prometheus.users = [ user ];
        web.apps = lib.mkMerge [
          (lib.genAttrs [ "frigate" "prowlarr" "sabnzbd" "slskd" ] (_: {
            localClients = [ user ];
          }))
          {
            start = {
              inherit port;
              forwardAuth = true;
            };
          }
        ];
      };
      services.authelia.instances.main.settings.access_control.rules = [
        {
          domain = [ hostname ];
          networks = map (address: "${address}/32") (
            [ (lib.head phoneAddresses) ] ++ map (name: hosts.${name}.tailnetAddress) operators
          );
          policy = "bypass";
        }
        {
          domain = [ hostname ];
          subject = [ "user:marcos" ];
          policy = "two_factor";
        }
      ];
    };

  flake.modules.nixos.desktop =
    { config, lib, ... }:
    {
      programs.chromium = lib.mkIf (lib.elem config.networking.hostName operators) {
        homepageLocation = "https://${hostname}";
        extraOpts = {
          HomepageIsNewTabPage = false;
          # 4: RestoreOnStartupIsURLs
          RestoreOnStartup = 4;
          RestoreOnStartupURLs = [ "https://${hostname}" ];
        };
      };
    };

  flake.modules.homeManager.desktop =
    { lib, osConfig, ... }:
    {
      programs.zen-browser.policies = lib.mkIf (lib.elem osConfig.networking.hostName operators) {
        Homepage = {
          URL = "https://${hostname}";
          Locked = true;
          StartPage = "homepage-locked";
        };
      };
    };
}
