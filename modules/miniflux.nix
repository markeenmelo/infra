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
      "NixOS Weekly" = "https://weekly.nixos.org/feeds/all.rss.xml";
      "NixOS Announcements" = "https://discourse.nixos.org/c/announcements/8.rss";
      GamingOnLinux = "https://www.gamingonlinux.com/article_rss.php";
    };
    Coding = {
      "Julia Evans" = "https://jvns.ca/atom.xml";
      "Simon Willison" = "https://simonwillison.net/atom/everything/";
      "Dan Luu" = "https://danluu.com/atom.xml";
      "fasterthanli.me" = "https://fasterthanli.me/index.xml";
      "Xe Iaso" = "https://xeiaso.net/blog.rss";
      "Mitchell Hashimoto" = "https://mitchellh.com/feed.xml";
      "Drew DeVault" = "https://drewdevault.com/blog/index.xml";
    };
    Tech = {
      Lobsters = "https://lobste.rs/rss";
      "Hacker News" = "https://hnrss.org/frontpage?points=200";
      "Ars Technica" = "https://feeds.arstechnica.com/arstechnica/index";
    };
    Security = {
      "Krebs on Security" = "https://krebsonsecurity.com/feed/";
      "selfh.st" = "https://selfh.st/rss/";
      Tailscale = "https://tailscale.com/blog/index.xml";
      "GrapheneOS releases" = "https://grapheneos.org/releases.atom";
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
