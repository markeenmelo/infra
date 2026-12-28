{ config, inputs, ... }:
let
  inherit (config.flake.modules.nixos) nixflix postgresql;
  inherit (config.fleet) domain;
  secretDir = "/run/arr-secrets";
  seerrApps = [
    "sonarr"
    "radarr"
  ];
  apps = [
    "sonarr"
    "radarr"
    "prowlarr"
  ];
  aurralCallback = "https://aurral.${domain}/sso/callback";
  easynewsPort = 8084;
  usenetIndexers = [
    {
      name = "NinjaCentral";
      baseUrl = "https://ninjacentral.co.za";
    }
    {
      name = "NZBgeek";
      baseUrl = "https://api.nzbgeek.info";
    }
    {
      name = "altHUB";
      baseUrl = "https://api.althub.co.za";
    }
    {
      name = "NzbPlanet";
      baseUrl = "https://api.nzbplanet.net";
    }
    {
      name = "Miatrix";
      baseUrl = "https://www.miatrix.com";
    }
    {
      name = "DrunkenSlug";
      baseUrl = "https://drunkenslug.com";
      priority = 50;
      "baseSettings.queryLimit" = 25;
      "baseSettings.grabLimit" = 5;
      "baseSettings.limitsUnit" = 0;
    }
    {
      name = "Easynews";
      schemaName = "Generic Newznab";
      baseUrl = "http://127.0.0.1:${toString easynewsPort}";
    }
  ];
  usenetServers = [
    {
      name = "Newshosting";
      host = "news.newshosting.com";
      connections = 100;
      priority = 0;
      retention = 6625;
    }
    {
      name = "Tweaknews";
      host = "newshosting.tweaknews.eu";
      connections = 40;
      priority = 1;
      retention = 4200;
    }
  ];
  # Authelia's opaque sub for marcos, the one account Radarr and Sonarr let in
  oidcSubject = "fd6defcb-1c72-4ca4-ae37-718835633b2e";
  storageProfile = "1080p Storage Efficient";
  storageQualities = [
    "WEBDL-1080p"
    "WEBRip-1080p"
    "Bluray-1080p"
  ];
  musicTiers = [
    "mp3-320"
    "m4a-320"
    "mp3-256"
    "m4a-256"
    "mp3-192"
    "m4a-192"
  ];

  namespaced =
    {
      config,
      lib,
      pkgs,
      ...
    }:
    let
      vpn = config.nixflix.vpn.namespace;
      inherit (config.vpnNamespaces.${vpn}) namespaceAddress bridgeAddress;
      authHosts = pkgs.writeText "arr-hosts" ''
        127.0.0.1 localhost
        ::1 localhost
        ${bridgeAddress} auth.${domain}
      '';
      secret = name: { _secret = "${secretDir}/${name}"; };
      confined = {
        enable = true;
        vpnNamespace = vpn;
      };
      rewriteScript =
        unit: rewrites:
        let
          script =
            (import "${inputs.nixflix}/modules/prowlarr/${unit}.nix" { inherit config lib pkgs; })
            .config.systemd.services."prowlarr-${unit}".content.script;
        in
        assert lib.all (part: lib.length (lib.splitString part script) == 2) (lib.attrNames rewrites);
        lib.mkForce (lib.replaceStrings (lib.attrNames rewrites) (lib.attrValues rewrites) script);
      aurralApi = import "${inputs.nixflix}/modules/aurral/apiUtil.nix" {
        inherit lib pkgs;
        cfg = config.nixflix.aurral;
      };
      storageEfficient = {
        quality_profiles = lib.mkDefault (
          lib.mkAfter [
            {
              name = storageProfile;
              min_format_score = 0;
              reset_unmatched_scores.enabled = true;
              upgrade = {
                allowed = false;
                until_quality = "1080p";
              };
              qualities = [
                {
                  name = "1080p";
                  qualities = storageQualities;
                }
              ];
            }
          ]
        );
        quality_definition.qualities = map (name: {
          inherit name;
          min = 0;
          preferred = 30;
          max = 31.7;
        }) storageQualities;
      };
    in
    {
      imports = [ nixflix ];
      vpnNamespaces.${config.nixflix.vpn.namespace}.piaRegion = "ca";
      nixflix = lib.mkMerge [
        {
          postgres.enable = true;
          notif.jellyfin = lib.genAttrs seerrApps (_: {
            enable = false;
          });
          vpn = {
            enable = true;
            wgConfFile = "/run/pia-${vpn}/wg.conf";
            allowedIngress = [ ];
          };
          usenetClients.sabnzbd = {
            enable = true;
            settings = {
              misc = {
                api_key = secret "sabnzbd-api-key";
                nzb_key = secret "sabnzbd-nzb-key";
                username = "";
                password = "";
                host_whitelist = "sabnzbd.${domain}";
                inet_exposure = 4;
                admin_dir = "${config.nixflix.stateDir}/sabnzbd/admin";
                log_dir = "${config.nixflix.stateDir}/sabnzbd/logs";
                unwanted_extensions = "exe, scr, com, bat, cmd, lnk, msi, vbs, ps1";
                action_on_unwanted_extensions = 2;
                check_new_rel = false;
                download_free = "200G";
                complete_free = "200G";
              };
              servers = map (server: {
                inherit (server)
                  name
                  host
                  connections
                  priority
                  retention
                  ;
                ssl_verify = "strict";
                username = secret "${lib.toLower server.name}-username";
                password = secret "newshosting-password";
              }) usenetServers;
            };
          };
          recyclarr = {
            enable = true;
            config = lib.genAttrs seerrApps (name: {
              ${name} = storageEfficient;
            });
          };
          prowlarr.config.indexers = map (
            indexer:
            lib.mkMerge [
              indexer
              {
                enable = true;
                priority = lib.mkDefault 10;
                apiKey = secret "${lib.toLower indexer.name}-api-key";
              }
            ]
          ) usenetIndexers;
        }
        (lib.genAttrs apps (name: {
          enable = true;
          vpn.enable = true;
          settings.server.bindaddress = namespaceAddress;
          config = {
            apiKey = secret "${name}-api-key";
            hostConfig = {
              username = null;
              password = null;
              authenticationMethod = lib.mkDefault "external";
              authenticationRequired = "enabled";
            };
          };
        }))
        {
          aurral = {
            enable = true;
            vpn.enable = true;
            apiKey = secret "aurral-api-key";
            settings.users.marcos = {
              role = "admin";
              password = secret "aurral-password";
            };
            oidc = {
              enable = true;
              issuer = "https://auth.${domain}";
              clientId = "aurral";
              clientSecret = secret "aurral-oidc-client-secret";
              redirectUri = aurralCallback;
              adminUsers = [ "marcos" ];
            };
          };
          slskd = {
            enable = true;
            username = "slskd";
            password = "slskd";
            apiKey = secret "slskd-api-key";
            settings = {
              web.authentication.disabled = true;
              soulseek = {
                username = secret "soulseek-username";
                password = secret "soulseek-password";
              };
            };
          };
        }
        (lib.genAttrs seerrApps (name: {
          config.hostConfig = {
            authenticationMethod = "oidc";
            trustedNetworks = bridgeAddress;
            oidc = {
              authority = "https://auth.${domain}";
              clientId = name;
              clientSecret = secret "${name}-oidc-client-secret";
              userIdentifier = oidcSubject;
            };
          };
        }))
      ];
      services.aurral.environment = {
        AURRAL_PUBLIC_URL = "https://aurral.${domain}";
        TRUST_PROXY = bridgeAddress;
        OIDC_ONLY = "true";
      };
      services.slskd.settings.remote_configuration = lib.mkOverride 40 true;
      users.users = lib.genAttrs [ "aurral" "slskd" ] (
        name: lib.mkForce { uid = config.nixflix.globals.uids.${name}; }
      );
      systemd.timers.slskd-port = {
        wantedBy = [ "timers.target" ];
        timerConfig = {
          OnActiveSec = "1min";
          OnUnitActiveSec = "5min";
        };
      };
      assertions =
        map
          (
            unit:
            let
              script = config.systemd.services."prowlarr-${unit}".script;
              count = part: lib.length (lib.splitString part script) - 1;
            in
            {
              assertion =
                count ''prowlarr-print-error "$RESPONSE_FILE"'' > 0
                &&
                  count "RESPONSE_FILE" == lib.foldl' (n: part: n + count part) 0 [
                    "RESPONSE_FILE=$(mktemp)"
                    ''> "$RESPONSE_FILE"''
                    ''-o "$RESPONSE_FILE"''
                    ''rm -f "$RESPONSE_FILE"''
                    ''prowlarr-print-error "$RESPONSE_FILE"''
                  ];
              message = "prowlarr-${unit} uses Prowlarr's response file other than by creating, writing, removing or passing it to nixflix's printError, so it may print API keys to the journal; check nixflix's script and redact it here. The check trusts printError's own redaction and does not see a body captured from curl's stdout.";
            }
          )
          [
            "indexers"
            "applications"
          ]
        ++ [
          {
            assertion =
              config.services.slskd.settings.web.https.disabled
              && lib.all (address: address == namespaceAddress) [
                config.nixflix.prowlarr.settings.server.bindaddress
                config.nixflix.slskd.settings.web.ip_address
                config.nixflix.usenetClients.sabnzbd.settings.misc.host
              ];
            message = "Prowlarr, slskd and SABnzbd have no login, so they must listen on the namespace address alone: JobOps and easynews-indexer are refused that address but share the loopback.";
          }
          {
            assertion =
              builtins.hashFile "sha256" "${inputs.nixflix}/modules/prowlarr/printError.nix"
              == "bb355b12a256c4a8b190977d9d716ea82ead21d052157d8f0aa0cbb463fdfa94";
            message = "nixflix changed printError, which the Prowlarr assertions trust to print only error messages with URLs cut to their host; read it, including what it prints for a body that is not JSON, then update this hash.";
          }
        ];
      systemd.services = lib.mkMerge [
        (lib.genAttrs seerrApps (_: {
          serviceConfig.BindReadOnlyPaths = [ "${authHosts}:/etc/hosts" ];
        }))
        {
          prowlarr-indexers = {
            wants = [ "easynews-indexer.service" ];
            after = [ "easynews-indexer.service" ];
            script = rewriteScript "indexers" {
              "exit \"$RC\"" =
                ''[ "$RC" -eq 0 ] || echo "<4>Some indexers failed to apply; see the errors above."'';
            };
          };
          aurral.serviceConfig.BindReadOnlyPaths = lib.mkForce [
            builtins.storeDir
            "${config.security.pki.caBundle}:/etc/ssl/certs/ca-certificates.crt"
            "${authHosts}:/etc/hosts"
            "/etc/netns/${vpn}/resolv.conf:/etc/resolv.conf:norbind"
          ];
          aurral-slskd.script = lib.mkAfter ''
            check_response "save music quality" "$(${
              aurralApi.apiCall "POST" "/settings" (
                builtins.toJSON {
                  qualityProfile = {
                    order = musicTiers;
                    enabled = musicTiers;
                    cutoff = lib.head musicTiers;
                    automaticUpgrades = false;
                  };
                }
              )
            })"
            check_response "read the default monitoring rules" "$(${
              aurralApi.apiCall "GET" "/library/monitoring/defaults" null
            })"
            RULES=$(${lib.getExe pkgs.jaq} -c '{ rules: (.rules + { types: ["album"] }) }' <<<"$BODY")
            check_response "save the default monitoring rules" "$(${
              aurralApi.apiCall "PUT" "/library/monitoring/defaults" "$RULES"
            })"
          '';
          slskd-port = {
            description = "Forward a PIA port to slskd";
            after = [ "slskd.service" ];
            vpnConfinement = confined;
            path = [
              pkgs.curl
              pkgs.iptables
              pkgs.jaq
              pkgs.wireguard-tools
            ];
            enableStrictShellChecks = true;
            serviceConfig = lib.mergeAttrsList [
              (import ./_sandboxed-service.nix)
              {
                Type = "oneshot";
                CapabilityBoundingSet = "CAP_NET_ADMIN";
                RestrictAddressFamilies = [
                  "AF_INET"
                  "AF_NETLINK"
                ];
                ProtectSystem = "strict";
                ProtectHome = true;
                RuntimeDirectory = "slskd-port";
                RuntimeDirectoryMode = "0700";
                RuntimeDirectoryPreserve = true;
                LoadCredential = [
                  "username:${config.sops.secrets.pia-username.path}"
                  "password:${config.sops.secrets.pia-password.path}"
                  "api-key:${secretDir}/slskd-api-key"
                ];
              }
            ];
            script = ''
              umask 077
              cd "$RUNTIME_DIRECTORY"
              get() { curl -fsS --retry 2 --max-time 20 "$@"; }
              server=$(wg show ${vpn}0 endpoints | cut -f2)
              server=''${server%:*}
              name=$(curl -sSk --max-time 20 -o /dev/null -w '%{certs}' "https://$server:19999/" |
                sed -n 's/^X509v3 Subject Alternative Name:DNS://p')
              [ -n "$name" ] || { echo "no name in the certificate of $server" >&2; exit 1; }
              pia() {
                get -G --connect-to "$name::$server:" --cacert ${../../assets/pia.crt} "https://$name:19999/$1" "''${@:2}" |
                  jaq -e 'select(.status == "OK")'
              }
              lease() {
                get --form "username=<$CREDENTIALS_DIRECTORY/username" --form "password=<$CREDENTIALS_DIRECTORY/password" \
                  https://www.privateinternetaccess.com/api/client/v2/token | jaq -je .token > token
                pia getSignature --data-urlencode token@token > lease
              }
              bind() {
                jaq -je .payload lease > payload && jaq -je .signature lease > signature &&
                  pia bindPort --data-urlencode payload@payload --data-urlencode signature@signature > /dev/null
              }
              { [ -e lease ] && bind; } || { lease; bind; }
              port=$(jaq -e '.payload | @base64d | fromjson | .port | numbers' lease)
              printf '%s\n' '*filter' ':slskd-port - [0:0]' "-A slskd-port -p tcp --dport $port -j ACCEPT" COMMIT |
                iptables-restore --noflush
              iptables -C INPUT -i ${vpn}0 -j slskd-port 2> /dev/null || iptables -A INPUT -i ${vpn}0 -j slskd-port
              printf 'X-API-Key: %s' "$(< "$CREDENTIALS_DIRECTORY/api-key")" |
                get -X PATCH -H @- --json "{\"soulseek\":{\"listenPort\":$port}}" -o /dev/null \
                  http://${config.nixflix.slskd.connectionAddress}:${toString config.nixflix.slskd.settings.web.port}/api/v0/options
            '';
          };
          seerr-jellyfin.after = [ "jellyfin.service" ];
          recyclarr.vpnConfinement = confined;
          sabnzbd-categories = {
            wantedBy = [ "sabnzbd.service" ];
            partOf = [ "sabnzbd.service" ];
          };
          easynews-indexer = {
            description = "Easynews search as a Newznab indexer for Prowlarr";
            wantedBy = [ "multi-user.target" ];
            vpnConfinement = confined;
            serviceConfig = lib.mergeAttrsList [
              (import ./_sandboxed-service.nix)
              {
                DynamicUser = true;
                Restart = "on-failure";
                RestartSec = "5s";
                EnvironmentFile = config.sops.templates."easynews-indexer.env".path;
                IPAddressDeny = [ namespaceAddress ];
                ExecStart = "${
                  lib.getExe (pkgs.callPackage ../../pkgs/easynews-indexer.nix { src = inputs.easynews-indexer; })
                } --bind 127.0.0.1:${toString easynewsPort} --threads 4";
              }
            ];
          };
        }
      ];
    };

  host =
    {
      config,
      lib,
      options,
      ...
    }:
    let
      vpn = config.nixflix.vpn.namespace;
      inherit (config.vpnNamespaces.${vpn}) namespaceAddress bridgeAddress;
      appPort = name: config.nixflix.${name}.config.hostConfig.port;
      secret = name: config.sops.secrets."arr-${name}".path;
      arrUnits = apps ++ [
        "aurral"
        "slskd"
        "sabnzbd"
        "easynews-indexer"
      ];
      hostUnits = {
        sonarr-api-key = [
          "seerr"
        ];
        radarr-api-key = [
          "seerr"
        ];
        seerr-api-key = [ "seerr" ];
        aurral-api-key = [ "aurral-env" ];
        aurral-oidc-client-secret = [ "aurral-oidc-env" ];
        slskd-api-key = [ "slskd-env" ];
        soulseek-username = [ "slskd-env" ];
        soulseek-password = [ "slskd-env" ];
      };
      appHeld = [
        "sonarr-api-key"
        "radarr-api-key"
        "prowlarr-api-key"
        "aurral-api-key"
        "aurral-password"
        "aurral-oidc-client-secret"
        "slskd-api-key"
        "soulseek-username"
        "soulseek-password"
        "sabnzbd-api-key"
        "sabnzbd-nzb-key"
        "newshosting-username"
        "newshosting-password"
        "tweaknews-username"
        "easynews-password"
        "easynews-api-key"
        "ninjacentral-api-key"
        "nzbgeek-api-key"
        "althub-api-key"
        "nzbplanet-api-key"
        "miatrix-api-key"
        "drunkenslug-api-key"
      ]
      ++ map (name: "${name}-oidc-client-secret") seerrApps;
      admitted =
        lib.concatMapStringsSep "\n"
          (
            app:
            ''ct state new oifname "${vpn}-br" meta skuid { ${
              lib.concatMapStringsSep ", " (user: toString config.users.users.${user}.uid) app.localClients
            } } tcp dport ${toString app.port} accept''
          )
          (
            lib.filter (app: app.address == namespaceAddress && app.localClients != [ ]) (
              lib.attrValues config.fleet.web.apps
            )
          );
      signedIn = [
        "prowlarr"
        "sabnzbd"
        "slskd"
      ];
    in
    {
      imports = [
        namespaced
        postgresql
      ];

      sops.templates."easynews-indexer.env" = {
        content = ''
          EASYNEWS_USER='${config.sops.placeholder.arr-newshosting-username}@newshosting.com'
          EASYNEWS_PASS='${config.sops.placeholder.arr-easynews-password}'
          NEWZNAB_APIKEY='${config.sops.placeholder.arr-easynews-api-key}'
        '';
        restartUnits = [ "easynews-indexer.service" ];
      };
      sops.secrets = lib.listToAttrs (
        map (
          name:
          lib.nameValuePair "arr-${name}" {
            key = "arr/${name}";
            path = lib.mkIf (lib.elem name appHeld) "${secretDir}/${name}";
            restartUnits =
              map (unit: "${unit}.service") (
                hostUnits.${name} or [ ] ++ lib.optionals (lib.elem name appHeld) arrUnits
              )
              ++ map (app: "seerr-${app}.timer") (lib.filter (app: name == "${app}-api-key") seerrApps);
          }
        ) (lib.unique (lib.attrNames hostUnits ++ appHeld))
      );

      nixflix.seerr = lib.mkMerge [
        {
          enable = true;
          vpn.enable = false;
          apiKey._secret = secret "seerr-api-key";
          settings.users.newPlexLogin = false;
          settings.users.localLogin = false;
        }
        (lib.genAttrs seerrApps (
          name:
          lib.mkMerge [
            options.nixflix.seerr.${name}.default
            {
              ${lib.head (lib.attrNames options.nixflix.seerr.${name}.default)}.activeProfileName =
                storageProfile;
            }
          ]
        ))
      ];

      fleet.web.apps = lib.mkMerge [
        (lib.genAttrs apps (name: {
          port = appPort name;
          address = namespaceAddress;
        }))
        (lib.genAttrs seerrApps (_: {
          localClients = [ config.nixflix.seerr.user ];
        }))
        (lib.genAttrs signedIn (_: {
          forwardAuth = true;
        }))
        {
          aurral = {
            inherit (config.nixflix.aurral) port;
            address = namespaceAddress;
          };
          slskd = {
            inherit (config.nixflix.slskd.settings.web) port;
            address = namespaceAddress;
          };
          sabnzbd = {
            inherit (config.nixflix.usenetClients.sabnzbd.settings.misc) port;
            address = namespaceAddress;
          };
          seerr = {
            inherit (config.nixflix.seerr) port;
            localClients = [
              "root"
              config.nixflix.seerr.user
            ];
          };
        }
      ];
      fleet.oidc.clients = lib.mkMerge [
        (lib.genAttrs seerrApps (name: {
          client_name = lib.toSentenceCase name;
          token_endpoint_auth_method = "client_secret_post";
          redirect_uris = [ "https://${name}.${domain}/signin-oidc" ];
        }))
        {
          aurral = {
            client_name = "Aurral";
            token_endpoint_auth_method = "client_secret_basic";
            redirect_uris = [ aurralCallback ];
          };
        }
      ];
      services.authelia.instances.main.settings.access_control.rules = [
        {
          domain = map (name: "${name}.${domain}") signedIn;
          subject = [ "user:marcos" ];
          policy = "two_factor";
        }
      ];
      vpnNamespaces.${vpn}.allowedEgress = [ bridgeAddress ];
      fleet.web.clients.arr-namespace = {
        addresses = [ namespaceAddress ];
        apps = [ "auth" ];
      };
      nixpkgs.config.allowUnfreePackages = [ "unrar" ];
      networking.nftables.tables.arr = {
        family = "inet";
        content = ''
          chain forward {
            type filter hook forward priority -200; policy accept;
            oifname "${vpn}-br" drop
            iifname "${vpn}-br" drop
          }
          chain input {
            type filter hook input priority -200; policy accept;
            iifname "${vpn}-br" ip saddr ${namespaceAddress} ip daddr ${bridgeAddress} tcp dport 443 accept
            iifname "${vpn}-br" ct state new drop
          }
          chain output {
            type filter hook output priority -150; policy accept;
            ${admitted}
            ct state new oifname "${vpn}-br" meta skuid != { ${
              lib.concatMapStringsSep ", " toString (
                [ 0 ] ++ lib.optional config.services.caddy.enable config.users.users.caddy.uid
              )
            } } reject
          }
        '';
      };

      systemd.timers = lib.genAttrs (map (name: "seerr-${name}") seerrApps) (unit: {
        wantedBy = [ "timers.target" ];
        timerConfig.OnActiveSec = "1min";
        restartTriggers = [ config.systemd.units."${unit}.service".unit ];
      });
      systemd.services = lib.genAttrs (map (name: "seerr-${name}") seerrApps) (_: {
        wantedBy = lib.mkForce [ ];
        restartIfChanged = false;
        startLimitIntervalSec = 3600;
        startLimitBurst = 15;
        serviceConfig = {
          RemainAfterExit = lib.mkForce false;
          Restart = "on-failure";
          RestartSec = "3min";
        };
      });
    };
in
{
  flake.modules.nixos.arr = host;
}
