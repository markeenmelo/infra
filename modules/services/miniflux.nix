{ config, ... }:
let
  inherit (config.flake.modules.nixos) postgresql;
  inherit (config.fleet) domain;
  port = 8080;
  user = "miniflux";
  uid = 370;
  hostname = "news.${domain}";
  admin = "marcos";
  feeds = {
    Linux = {
      "LWN.net" = "https://lwn.net/headlines/rss";
      Phoronix = "https://www.phoronix.com/rss.php";
      "NixOS Announcements" = "https://discourse.nixos.org/c/announcements/8.rss";
      GamingOnLinux = "https://www.gamingonlinux.com/article_rss.php";
      Noctalia = "https://noctalia.dev/rss.xml";
    };
    Tech = {
      "Hacker News" = "https://hnrss.org/frontpage?points=200";
    };
    Security = {
      "Krebs on Security" = "https://krebsonsecurity.com/feed/";
      "selfh.st" = "https://selfh.st/rss/";
      Tailscale = "https://tailscale.com/blog/index.xml";
      "GrapheneOS releases" = "https://grapheneos.org/releases.atom";
    };
    Core = {
      "deploy-rs releases" = "https://github.com/serokell/deploy-rs/releases.atom";
      "disko releases" = "https://github.com/nix-community/disko/releases.atom";
      "flake-parts changelog" =
        "https://github.com/hercules-ci/flake-parts/commits/main/ChangeLog.md.atom";
      "Home Manager news" =
        "https://github.com/nix-community/home-manager/commits/master/modules/misc/news.atom";
      "import-tree releases" = "https://github.com/denful/import-tree/releases.atom";
      "Limine releases" = "https://github.com/Limine-Bootloader/Limine/releases.atom";
      "microvm.nix changelog" =
        "https://github.com/microvm-nix/microvm.nix/commits/main/CHANGELOG.md.atom";
      "Nix releases" = "https://github.com/NixOS/nix/releases.atom";
      "nixos-anywhere releases" = "https://github.com/nix-community/nixos-anywhere/releases.atom";
      "nvf releases" = "https://github.com/NotAShelf/nvf/releases.atom";
      OpenTofu = "https://opentofu.org/blog/rss.xml";
      "Preservation commits" = "https://github.com/nix-community/preservation/commits/main.atom";
      "restic releases" = "https://github.com/restic/restic/releases.atom";
      "SOPS releases" = "https://github.com/getsops/sops/releases.atom";
      "sops-nix module commits" = "https://github.com/Mic92/sops-nix/commits/master/modules.atom";
      "Tailscale security" = "https://tailscale.com/security-bulletins/index.xml";
      "vulnix releases" = "https://github.com/nix-community/vulnix/releases.atom";
    };
    Self-hosted = {
      Actual = "https://actualbudget.org/blog/rss.xml";
      "Alloy releases" = "https://github.com/grafana/alloy/releases.atom";
      "Aurral in nixpkgs" = "https://github.com/NixOS/nixpkgs/commits/master/pkgs/by-name/au/aurral.atom";
      "Authelia releases" = "https://github.com/authelia/authelia/releases.atom";
      "Caddy releases" = "https://github.com/caddyserver/caddy/releases.atom";
      CrowdSec = "https://www.crowdsec.net/blog/rss.xml";
      Forgejo = "https://forgejo.org/rss.xml";
      "Frigate releases" = "https://github.com/blakeblackshear/frigate/releases.atom";
      "Garage releases" = "https://git.deuxfleurs.fr/Deuxfleurs/garage/releases.rss";
      "Grafana releases" = "https://github.com/grafana/grafana/releases.atom";
      "Hermes releases" = "https://github.com/NousResearch/hermes-agent/releases.atom";
      "Home Assistant alerts" = "https://alerts.home-assistant.io/feed.xml";
      "Homepage releases" = "https://github.com/gethomepage/homepage/releases.atom";
      "Immich releases" = "https://github.com/immich-app/immich/releases.atom";
      "Invidious releases" = "https://github.com/iv-org/invidious/releases.atom";
      Jellyfin = "https://jellyfin.org/posts/rss.xml";
      "JobOps releases" = "https://github.com/DaKheera47/job-ops/releases.atom";
      "lldap releases" = "https://github.com/lldap/lldap/releases.atom";
      "Loki releases" = "https://github.com/grafana/loki/releases.atom";
      "Mealie releases" = "https://github.com/mealie-recipes/mealie/releases.atom";
      Miniflux = "https://miniflux.app/feed.xml";
      "MinusPod releases" = "https://github.com/ttlequals0/MinusPod/releases.atom";
      "niks3 releases" = "https://github.com/Mic92/niks3/releases.atom";
      "nixflix releases" = "https://github.com/kiriwalawren/nixflix/releases.atom";
      "ntfy releases" = "https://github.com/binwiederhier/ntfy/releases.atom";
      "OpenCloud releases" = "https://github.com/opencloud-eu/opencloud/releases.atom";
      "OpenZFS releases" = "https://github.com/openzfs/zfs/releases.atom";
      "oPodSync releases" = "https://github.com/kd2org/opodsync/releases.atom";
      "Paseo releases" = "https://github.com/getpaseo/paseo/releases.atom";
      "PostgreSQL versions" = "https://www.postgresql.org/versions.rss";
      "Prometheus releases" = "https://github.com/prometheus/prometheus/releases.atom";
      "Prowlarr releases" = "https://github.com/Prowlarr/Prowlarr/releases.atom";
      "Radarr releases" = "https://github.com/Radarr/Radarr/releases.atom";
      "Radicale releases" = "https://github.com/Kozea/Radicale/releases.atom";
      "Recyclarr releases" = "https://github.com/recyclarr/recyclarr/releases.atom";
      "SABnzbd releases" = "https://github.com/sabnzbd/sabnzbd/releases.atom";
      "Seerr releases" = "https://github.com/seerr-team/seerr/releases.atom";
      "slskd releases" = "https://github.com/slskd/slskd/releases.atom";
      "Sonarr releases" = "https://github.com/Sonarr/Sonarr/releases.atom";
      "SparkyFitness releases" = "https://github.com/CodeWithCJ/SparkyFitness/releases.atom";
      "Wallos releases" = "https://github.com/ellite/Wallos/releases.atom";
    };
  };
in
{
  flake.modules.nixos.miniflux =
    {
      config,
      lib,
      pkgs,
      ...
    }:
    let
      secret = name: units: {
        key = "miniflux/${name}";
        restartUnits = units;
      };
      outline =
        attrs:
        "<outline ${lib.concatStrings (lib.mapAttrsToList (k: v: ''${k}="${lib.escapeXML v}" '') attrs)}";
      rendered = pkgs.writeText "miniflux-feeds.xml" ''
        <?xml version="1.0" encoding="UTF-8"?>
        <opml version="2.0">
        <head><title>Declared feeds</title></head>
        <body>
        ${
          lib.concatStrings (
            lib.mapAttrsToList (category: entries: ''
              ${outline { text = category; }}>
              ${
                lib.concatStrings (
                  lib.mapAttrsToList (title: url: ''
                    ${
                      outline {
                        type = "rss";
                        text = title;
                        xmlUrl = url;
                      }
                    }/>
                  '') entries
                )
              }</outline>
            '') feeds
          )
        }</body>
        </opml>
      '';
      opml = pkgs.runCommand "miniflux-feeds.opml" { } ''
        ${lib.getExe' pkgs.libxml2 "xmllint"} --noout ${rendered}
        cp ${rendered} $out
      '';
    in
    {
      imports = [ postgresql ];
      users.users.${user} = {
        isSystemUser = true;
        group = user;
        inherit uid;
      };
      users.groups.${user}.gid = uid;
      sops = {
        secrets = {
          miniflux-admin-password = secret "admin-password" [ ];
          miniflux-oidc-client-secret = secret "oidc-client-secret" [ "miniflux.service" ];
        };
        templates = {
          "miniflux-admin.env" = {
            content = ''
              ADMIN_USERNAME='${admin}'
              ADMIN_PASSWORD='${config.sops.placeholder.miniflux-admin-password}'
            '';
            restartUnits = [ "miniflux.service" ];
          };
          miniflux-netrc = {
            content = "machine 127.0.0.1 login ${admin} password ${config.sops.placeholder.miniflux-admin-password}\n";
            restartUnits = [ "miniflux-feeds.service" ];
          };
        };
      };
      services.miniflux = {
        enable = true;
        adminCredentialsFile = config.sops.templates."miniflux-admin.env".path;
        config = {
          LISTEN_ADDR = "127.0.0.1:${toString port}";
          BASE_URL = "https://${hostname}/";
          OAUTH2_PROVIDER = "oidc";
          OAUTH2_CLIENT_ID = "miniflux";
          OAUTH2_CLIENT_SECRET_FILE = "/run/credentials/miniflux.service/oidc-client-secret";
          OAUTH2_REDIRECT_URL = "https://${hostname}/oauth2/oidc/callback";
          OAUTH2_OIDC_DISCOVERY_ENDPOINT = "https://auth.${domain}";
          OAUTH2_OIDC_PROVIDER_NAME = "Authelia";
        };
      };
      systemd.services = {
        miniflux = {
          wants = [
            "authelia-main.service"
            "caddy.service"
          ];
          after = [
            "authelia-main.service"
            "caddy.service"
          ];
          serviceConfig.LoadCredential = [
            "oidc-client-secret:${config.sops.secrets.miniflux-oidc-client-secret.path}"
          ];
        };
        miniflux-feeds = {
          description = "Subscribe Miniflux's admin to the declared feeds";
          wantedBy = [ "miniflux.service" ];
          requires = [ "miniflux.service" ];
          after = [ "miniflux.service" ];
          enableStrictShellChecks = true;
          serviceConfig = {
            Type = "oneshot";
            RemainAfterExit = true;
            DynamicUser = true;
            User = user;
            LoadCredential = [ "netrc:${config.sops.templates.miniflux-netrc.path}" ];
          };
          script = ''
            ${lib.getExe pkgs.curl} --fail-with-body --silent --show-error \
              --retry 5 --retry-connrefused --retry-delay 2 \
              --netrc-file "$CREDENTIALS_DIRECTORY/netrc" \
              --data-binary @${opml} http://127.0.0.1:${toString port}/v1/import
          '';
        };
      };
      fleet = {
        web.apps.news = {
          inherit port;
          localClients = [ user ];
        };
        oidc.clients.miniflux = {
          client_name = "Miniflux";
          token_endpoint_auth_method = "client_secret_basic";
          redirect_uris = [ "https://${hostname}/oauth2/oidc/callback" ];
        };
      };
    };
}
