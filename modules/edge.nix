{ config, lib, ... }:
let
  inherit (config.flake.modules.nixos) caddy;
  inherit (config.fleet) domain;
  declared = config.flake.nixosConfigurations.bastion.config.fleet.web.apps;
  bastion = config.fleet.hosts.bastion.tailnetAddress;
  edge = config.fleet.hosts.edge.tailnetAddress;
  port = config.fleet.publicPort;
  served = apps: lib.filterAttrs (_: app: app.public) apps;
  hostnames = apps: map (name: "${name}.${domain}") (lib.attrNames (served apps));
  policy =
    {
      lib,
      pkgs,
      logDir,
      apps,
    }:
    let
      published = served apps;
      names = hostnames apps;
      hosting = {
        amazon = [
          16509
          14618
        ];
        google = [
          15169
          396982
        ];
        microsoft = [ 8075 ];
        digitalocean = [ 14061 ];
        ovh = [ 16276 ];
        linode = [ 63949 ];
        vultr = [ 20473 ];
        hetzner = [ 24940 ];
        oracle = [ 31898 ];
        alibaba = [
          45102
          37963
        ];
        tencent = [
          132203
          45090
        ];
        contabo = [ 51167 ];
        scaleway = [ 12876 ];
        m247 = [ 9009 ];
        leaseweb = [ 60781 ];
        datacamp = [ 60068 ];
      };
      crawlers = [
        "GPTBot"
        "ChatGPT-User"
        "OAI-SearchBot"
        "ClaudeBot"
        "Claude-Web"
        "anthropic-ai"
        "CCBot"
        "Bytespider"
        "Amazonbot"
        "PerplexityBot"
        "Applebot"
        "meta-externalagent"
        "FacebookBot"
        "Diffbot"
        "ImagesiftBot"
        "Omgilibot"
        "cohere-ai"
        "YouBot"
        "Googlebot"
        "bingbot"
        "YandexBot"
        "Baiduspider"
        "DuckDuckBot"
        "AhrefsBot"
        "SemrushBot"
        "MJ12bot"
        "DotBot"
        "PetalBot"
        "DataForSeoBot"
        "BLEXBot"
        "Scrapy"
        "HeadlessChrome"
        "PhantomJS"
      ];
      logFilter = ''
        fields {
          request>headers>Authorization delete
          request>headers>Proxy-Authorization delete
          request>headers>Cookie delete
          resp_headers>Set-Cookie delete
          resp_headers>Location delete
          request>headers>X-Emby-Token delete
          request>headers>X-Mediabrowser-Token delete
          request>headers>X-Emby-Authorization delete
          request>headers>X-Api-Key delete
          request>headers>X-Immich-User-Token delete
          request>headers>X-Immich-Session-Token delete
          request>headers>X-Immich-Share-Key delete
          request>headers>Public-Token delete
          request>headers>Referer delete
          request>uri multi_regexp {
            regexp "[?].*" ""
            regexp "^/s/[^/]+" "/s/REDACTED"
            regexp "^/share/[^/]+" "/share/REDACTED"
            regexp "^/files/link/public/[^/]+" "/files/link/public/REDACTED"
            regexp "^(/remote.php)?/dav/public-files/[^/]+" "/dav/public-files/REDACTED"
            regexp "^/data/[^/]+" "/data/REDACTED"
            regexp "^/ocs/v[12][.]php/apps/files_sharing/api/v1/tokeninfo/(un)?protected/[^/]+" "/ocs/apps/files_sharing/api/v1/tokeninfo/REDACTED"
          }
        }
      '';
      abroad =
        {
          name,
          hosts,
          countries,
        }:
        ''
          @${name}-abroad {
            ${hosts}
            not remote_ip 127.0.0.0/8 ::1
            not {
              maxmind_geolocation {
                db_path ${pkgs.dbip-country-lite.mmdb}
                allow_countries ${lib.concatStringsSep " " countries}
              }
            }
          }
        '';
      geofences =
        lib.mapAttrsToList (name: app: {
          inherit name;
          inherit (app) countries;
          hosts = "host ${name}.${domain}";
        }) published
        ++ [
          {
            name = "unpublished";
            hosts = lib.optionalString (names != [ ]) "not host ${lib.concatStringsSep " " names}";
            countries =
              (config.flake.nixosConfigurations.bastion.options.fleet.web.apps.type.getSubOptions [ ])
              .countries.default;
          }
        ];
      site =
        name: app:
        ''
          @${name} host ${name}.${domain}
          handle @${name} {
        ''
        + lib.optionalString app.forwardAuth ''
          import authelia
        ''
        + lib.optionalString app.media "import media\n"
        + lib.optionalString (name != "auth") ''
          import session
        ''
        + lib.concatImapStrings (i: matcher: ''
          @${name}-denied-${toString i} {
            ${matcher}
          }
          log_append @${name}-denied-${toString i} edge_denied path
          respond @${name}-denied-${toString i} 404
        '') (app.denied ++ app.blocked)
        + ''
            reverse_proxy ${app.address}:${toString app.port} {
              stream_close_delay 5m
            }
          }
        '';
    in
    {
      errorLog = ''
        level ERROR
        format filter {
          wrap console
          ${logFilter}
        }
      '';
      accessLog = ''
        output file ${logDir}/access.log {
          mode 0640
          roll_keep_for 168h
        }
        format filter {
          wrap json
          ${logFilter}
        }
      '';
      extraConfig = ''
        import porkbun
        import headers
        @crawler header_regexp User-Agent "(?i)(${lib.concatStringsSep "|" crawlers})"
        ${lib.optionalString (names != [ ]) ''
          @robots {
            path /robots.txt
            host ${lib.concatStringsSep " " names}
          }
        ''}
        ${lib.concatMapStrings abroad geofences}
        @hosting {
          not remote_ip 127.0.0.0/8 ::1
          not {
            maxmind_geolocation {
              db_path ${pkgs.dbip-asn-lite.mmdb}
              deny_asn ${lib.concatMapStringsSep " " toString (lib.concatLists (lib.attrValues hosting))}
            }
          }
        }
        import identity
        route {
          ${lib.concatMapStrings (name: ''
            log_append @${name}-abroad <edge_denied abroad
            abort @${name}-abroad
          '') (map (fence: fence.name) geofences)}
          log_append @hosting <edge_denied hosting
          abort @hosting
          log_append @crawler <edge_denied crawler
          abort @crawler
          ${lib.optionalString (names != [ ]) ''
            respond @robots <<TXT
              User-agent: *
              Disallow: /
              TXT 200
          ''}
          rate_limit {
            zone address {
              key {remote_host}
              events 3000
              window 1m
            }
          }
          ${lib.concatStrings (lib.mapAttrsToList site published)}
          handle {
            abort
          }
        }
      '';
    };
in
{
  options.fleet.publicPort = lib.mkOption {
    type = lib.types.port;
    description = "Port on bastion's tailnet address where its Caddy terminates TLS for the connections the edge passes through; the `tofu` app hands it to `opentofu/tailscale` as `fleet.ports.public`.";
  };
  config.fleet.publicPort = 8443;

  config.flake.modules.nixos.public-proxy =
    {
      config,
      lib,
      pkgs,
      ...
    }:
    let
      rules = policy {
        inherit lib pkgs;
        apps = config.fleet.web.apps;
        inherit (config.services.caddy) logDir;
      };
    in
    {
      imports = [ caddy ];
      services.caddy = {
        globalConfig = ''
          servers :${toString port} {
            listener_wrappers {
              proxy_protocol {
                allow ${edge}/32
                fallback_policy reject
                timeout 5s
              }
              tls
            }
            protocols h1 h2
          }
        '';
        logFormat = rules.errorLog;
        virtualHosts.public = {
          hostName = "*.${domain}:${toString port}";
          logFormat = rules.accessLog;
          inherit (rules) extraConfig;
        };
      };
      systemd.services.caddy.serviceConfig.LogsDirectoryMode = "0750";
      preservation.preserveAt."/persist".directories = [
        {
          directory = config.services.caddy.logDir;
          user = config.services.caddy.user;
          group = config.services.caddy.group;
          mode = "0750";
        }
      ];
      networking.firewall.extraInputRules = ''
        iifname "${config.services.tailscale.interfaceName}" ip saddr ${edge} tcp dport ${toString port} accept
      '';
    };

  config.flake.modules.nixos.passthrough = {
    services.nginx = {
      enable = true;
      appendConfig = "worker_rlimit_nofile 65536;";
      eventsConfig = "worker_connections 32768;";
      streamConfig = ''
        limit_conn_zone $binary_remote_addr zone=source:1m;
        server {
          listen 443;
          proxy_pass ${bastion}:${toString port};
          proxy_protocol on;
          proxy_connect_timeout 5s;
          limit_conn source 32;
        }
      '';
      virtualHosts.redirect = {
        default = true;
        extraConfig = "access_log off;";
        locations."/".return = "308 https://$host$request_uri";
      };
    };
    fleet.probes = lib.mapAttrs (name: _: "https://${name}.${domain}") (served declared);
    networking.hosts."127.0.0.1" = hostnames declared;
    networking.firewall.allowedTCPPorts = [
      80
      443
    ];
  };
}
