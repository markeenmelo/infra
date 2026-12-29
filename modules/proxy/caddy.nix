{ config, lib, ... }:
let
  permissions = {
    camera = "()";
    microphone = "()";
    geolocation = "()";
    payment = "()";
    usb = "()";
    browsing-topics = "()";
  };
  policy =
    allowed:
    lib.concatStringsSep ", " (lib.mapAttrsToList (feature: origins: "${feature}=${origins}") allowed);
  identityHeaders =
    let
      names = [
        "Remote-User"
        "X-Remote-User"
        "Remote-Groups"
        "Remote-Email"
        "Remote-Name"
        "X-Forwarded-User"
        "X-Forwarded-Groups"
        "X-Forwarded-Email"
        "X-Forwarded-Preferred-Username"
        "X-Forwarded-Access-Token"
        "X-Real-IP"
        "Forwarded"
      ];
    in
    lib.concatMap (
      name:
      let
        parts = lib.splitString "-" name;
      in
      lib.foldl'
        (
          spellings: part:
          lib.concatMap (s: [
            "${s}-${part}"
            "${s}_${part}"
          ]) spellings
        )
        [
          (lib.head parts)
        ]
        (lib.tail parts)
    ) names;
in
{
  options.fleet.domain = lib.mkOption {
    type = lib.types.str;
    description = "The domain every public and LAN hostname sits under.";
  };
  config.fleet.domain = "marcosmelo.dev";

  config.flake.modules.nixos.base =
    { lib, ... }:
    {
      options.fleet.web.apps = lib.mkOption {
        default = { };
        description = "Apps this host serves, by subdomain: the LAN proxy routes each to its address and port, and the public proxy does the same for the public ones, behind their denied and blocked paths.";
        type = lib.types.attrsOf (
          lib.types.submodule {
            options = {
              port = lib.mkOption {
                type = lib.types.port;
                description = "Port the proxies reach the app at, on `address`.";
              };
              address = lib.mkOption {
                type = lib.types.str;
                default = "127.0.0.1";
                description = "Address the proxies reach the app at, for an app confined to another network namespace or running on another host the proxies reach over the tailnet.";
              };
              public = lib.mkOption {
                type = lib.types.bool;
                default = false;
                description = "Whether the public proxy serves the app to the internet.";
              };
              denied = lib.mkOption {
                type = lib.types.listOf lib.types.str;
                default = [ ];
                description = "Caddy matcher bodies the public proxy answers with 404, for admin paths that only the LAN and the tailnet reach.";
              };
              blocked = lib.mkOption {
                type = lib.types.listOf lib.types.str;
                default = [ ];
                description = "Caddy matcher bodies both proxies answer with 404, for routes closed on the LAN and the tailnet too, such as an app's unauthenticated setup endpoint.";
              };
              countries = lib.mkOption {
                type = lib.types.nonEmptyListOf lib.types.str;
                default = [ "CA" ];
                description = "ISO country codes the public proxy admits the app from; it aborts every other client.";
              };
              forwardAuth = lib.mkOption {
                type = lib.types.bool;
                default = false;
                description = "Whether both proxies ask Authelia first and pass the app only the identity headers it returns, for apps that trust `Remote-User`, whose own login is off or whose login is too weak alone.";
              };
              media = lib.mkOption {
                type = lib.types.bool;
                default = false;
                description = "Whether the app's own pages may use the camera and microphone, which the default Permissions-Policy denies.";
              };
              localClients = lib.mkOption {
                type = lib.types.listOf lib.types.str;
                default = [ ];
                description = "Accounts besides Caddy whose processes may connect to an app on `127.0.0.1`: its port gets a loopback guard admitting Caddy and these. For an app in the arr namespace, arr.nix lets them through its firewall table instead.";
              };
            };
          }
        );
      };
      options.fleet.web.clients = lib.mkOption {
        default = { };
        description = "Clients the LAN proxy serves only some apps, by matcher name: a request from one of `addresses` for any other app is aborted before the app routes.";
        type = lib.types.attrsOf (
          lib.types.submodule {
            options = {
              addresses = lib.mkOption {
                type = lib.types.nonEmptyListOf lib.types.str;
                description = "Source addresses the LAN proxy sees the client connect from.";
              };
              apps = lib.mkOption {
                type = lib.types.nonEmptyListOf lib.types.str;
                description = "Subdomains of `fleet.web.apps` the client may reach.";
              };
              paths = lib.mkOption {
                type = lib.types.attrsOf (lib.types.nonEmptyListOf lib.types.str);
                default = { };
                description = "Caddy path matchers, by subdomain in `apps`, that limit the client to those paths of that app.";
              };
            };
          }
        );
      };
      config.networking.nftables.enable = true;
    };

  config.flake.checks =
    import ../nix/_host-checks.nix { inherit config lib; } "caddyfile"
      (nixos: nixos.config.services.caddy.enable)
      (
        name: nixos:
        let
          inherit (nixos.config.services) caddy;
          auth = nixos.config.fleet.web.apps.auth or null;
          edge = config.fleet.hosts.edge.tailnetAddress;
          limits = lib.concatLists (
            lib.mapAttrsToList (
              _: client:
              lib.mapAttrsToList (app: paths: {
                host = "${app}.${config.fleet.domain}";
                ranges = client.addresses;
                inherit paths;
              }) client.paths
            ) nixos.config.fleet.web.clients
          );
          clients = lib.mapAttrsToList (_: client: {
            ranges = client.addresses;
            hosts = map (app: "${app}.${config.fleet.domain}") client.apps;
          }) nixos.config.fleet.web.clients;
          published = nixos.extendModules {
            modules = [
              {
                fleet.web.apps = lib.mapAttrs (_: _: { public = lib.mkForce true; }) nixos.config.fleet.web.apps;
              }
            ];
          };
        in
        nixos.pkgs.runCommand "caddyfile-${name}" { } ''
          for file in ${caddy.configFile} ${published.config.services.caddy.configFile}; do
            sed "s|${caddy.logDir}|$TMPDIR|g" "$file" > Caddyfile
            HOME=$TMPDIR XDG_DATA_HOME=$TMPDIR XDG_CONFIG_HOME=$TMPDIR \
              ${caddy.package}/bin/caddy validate --config Caddyfile --adapter caddyfile
            ${caddy.package}/bin/caddy adapt --config Caddyfile --adapter caddyfile > config.json
            ${lib.getExe nixos.pkgs.jaq} -e --argjson expected '${builtins.toJSON identityHeaders}' '
              [ .apps.http.servers[].routes[]
                | [ .handle[]? | if .handler == "subroute"
                      then .routes[] | has("match") as $matched | .handle[] | { $matched, handler: . }
                      else { matched: false, handler: . } end ] as $steps
                | ($steps | to_entries | map(select(.value.handler | tojson | test("reverse_proxy"))) | map(.key) | min) as $proxy
                | select($proxy != null)
                | $expected - [ $steps[:$proxy][] | select(.matched | not) | .handler
                                | select(.handler == "headers") | .request.delete // [] | .[] ]
                | length == 0 ]
              | length > 0 and all' config.json > /dev/null
            ${lib.getExe nixos.pkgs.jaq} -e --argjson limits '${builtins.toJSON limits}' \
              -f ${../../assets/caddy-client-paths.jq} config.json > /dev/null
            ${lib.getExe nixos.pkgs.jaq} -e --argjson clients '${builtins.toJSON clients}' \
              -f ${../../assets/caddy-client-apps.jq} config.json > /dev/null
            ${lib.optionalString
              (lib.any (app: app.address == edge) (lib.attrValues nixos.config.fleet.web.apps))
              ''
                ${lib.getExe nixos.pkgs.jaq} -e --arg edge ${edge} \
                  -f ${../../assets/caddy-remote.jq} config.json > /dev/null
              ''
            }
            ${lib.optionalString (auth != null) ''
              ${lib.getExe nixos.pkgs.jaq} -e --arg auth ${auth.address}:${toString auth.port} \
                -f ${../../assets/caddy-session.jq} config.json > /dev/null
            ''}
          done
          touch $out
        ''
      );

  config.flake.modules.nixos.caddy =
    {
      config,
      lib,
      pkgs,
      ...
    }:
    {
      key = "fleet-caddy";
      assertions = [
        {
          assertion =
            config.fleet.web.apps ? auth
            || !lib.any (app: app.forwardAuth) (lib.attrValues config.fleet.web.apps);
          message = "An app with forwardAuth needs Authelia (fleet.web.apps.auth) on the same host.";
        }
      ];
      fleet.scrapeTargets.caddy = 19290;
      fleet.alerts."Proxy server errors" = {
        expr = "(sum by (instance) (increase(caddy_http_request_duration_seconds_count{code=~\"5..\"}[15m])) > 10) / sum by (instance) (increase(caddy_http_request_duration_seconds_count[15m]))";
        threshold = 0.1;
        summary = "Caddy on {{ $labels.instance }} answered more than 10% of requests, and more than 10 in all, with a server error for 15 minutes";
      };
      fleet.loopbackGuards = lib.mkMerge [
        {
          caddy-admin = {
            ports = [ 2019 ];
            users = [
              "root"
              config.services.caddy.user
            ];
          };
        }
        (lib.mapAttrs' (
          name: app:
          lib.nameValuePair "web-${name}" {
            ports = [ app.port ];
            users = [ config.services.caddy.user ] ++ app.localClients;
          }
        ) (lib.filterAttrs (_: app: app.address == "127.0.0.1") config.fleet.web.apps))
      ];
      sops = {
        secrets = lib.genAttrs [ "PORKBUN_API_KEY" "PORKBUN_SECRET_KEY" ] (_: {
          sopsFile = ../../secrets/porkbun/api.yaml;
        });
        templates.caddy-env = {
          content = ''
            PORKBUN_API_KEY=${config.sops.placeholder.PORKBUN_API_KEY}
            PORKBUN_SECRET_KEY=${config.sops.placeholder.PORKBUN_SECRET_KEY}
          '';
          restartUnits = [ "caddy.service" ];
        };
      };
      services.caddy = {
        enable = true;
        package = pkgs.callPackage ../../pkgs/caddy.nix { };
        environmentFile = config.sops.templates.caddy-env.path;
        globalConfig = ''
          acme_ca https://acme-v02.api.letsencrypt.org/directory
          grace_period 1m
          metrics
        '';
        extraConfig = ''
          (porkbun) {
            tls {
              dns porkbun {
                api_key {env.PORKBUN_API_KEY}
                api_secret_key {env.PORKBUN_SECRET_KEY}
              }
              resolvers 1.1.1.1 9.9.9.9
            }
          }
          (headers) {
            header {
              Strict-Transport-Security "max-age=63072000; includeSubDomains"
              X-Content-Type-Options nosniff
              Referrer-Policy no-referrer
              X-Robots-Tag "noindex, nofollow, noarchive, nosnippet, noimageindex"
              ?X-Frame-Options SAMEORIGIN
              ?Permissions-Policy "${policy permissions}"
              ?Cross-Origin-Opener-Policy same-origin-allow-popups
              -Server
              -Via
              -X-Powered-By
            }
          }
          (media) {
            header Permissions-Policy "${
              policy (
                lib.recursiveUpdate permissions {
                  camera = "(self)";
                  microphone = "(self)";
                }
              )
            }"
          }
          (remote) {
            header {
              -Set-Cookie
              -Clear-Site-Data
              Content-Security-Policy "default-src 'none'; sandbox"
            }
          }
          (identity) {
            ${lib.concatMapStrings (header: "request_header -${header}\n") identityHeaders}
          }
          ${lib.optionalString (config.fleet.web.apps ? auth) ''
            (authelia) {
              forward_auth ${config.fleet.web.apps.auth.address}:${toString config.fleet.web.apps.auth.port} {
                uri /api/authz/forward-auth
                copy_headers Remote-User Remote-Groups Remote-Email Remote-Name
              }
            }
          ''}
          (session) {
            ${lib.optionalString (config.fleet.web.apps ? auth) ''
              request_header Cookie "${config.services.authelia.instances.main.settings.session.name}=[^;]*;?[ ]*" ""
            ''}
          }
          :19290 {
            bind 127.0.0.1
            metrics
          }
        '';
      };
      systemd.services.caddy.serviceConfig.StateDirectoryMode = "0700";
      preservation.preserveAt."/persist".directories = [
        {
          directory = config.services.caddy.dataDir;
          user = config.services.caddy.user;
          group = config.services.caddy.group;
          mode = "0700";
        }
      ];
    };
}
