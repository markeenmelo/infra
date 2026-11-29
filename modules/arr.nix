{ config, inputs, ... }:
let
  inherit (config.flake.modules.nixos) nixflix postgresql;
  inherit (config.fleet) domain;
  secretDir = "/run/arr-secrets";
  exporterPorts = {
    sonarr = 19708;
    radarr = 19709;
    prowlarr = 19710;
  };
  seerrApps = [
    "sonarr"
    "radarr"
  ];
  apps = [
    "sonarr"
    "radarr"
    "prowlarr"
  ];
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
    }
    {
      name = "Usenet Crawler";
      schemaName = "Generic Newznab";
      baseUrl = "https://www.usenet-crawler.com";
      priority = 50;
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
      appPort = name: config.nixflix.${name}.config.hostConfig.port;
      confined = {
        enable = true;
        vpnNamespace = vpn;
      };
      media = dirOf config.nixflix.mediaDir;
      withoutResponseBody =
        unit: rewrites:
        let
          script =
            (import "${inputs.nixflix}/modules/prowlarr/${unit}.nix" { inherit config lib pkgs; })
            .config.systemd.services."prowlarr-${unit}".content.script;
          dump = ''cat "$RESPONSE_FILE"'';
          from = [ dump ] ++ lib.attrNames rewrites;
        in
        assert lib.hasInfix dump script;
        assert lib.all (part: lib.length (lib.splitString part script) == 2) (lib.attrNames rewrites);
        lib.mkForce (
          lib.replaceStrings from (
            [ ''echo "Response body omitted: it may echo API keys."'' ] ++ lib.attrValues rewrites
          ) script
        );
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
                username = "marcos";
                password = secret "password";
                host_whitelist = "sabnzbd.${domain}";
                inet_exposure = 4;
                admin_dir = "${config.nixflix.stateDir}/sabnzbd/admin";
                log_dir = "${config.nixflix.stateDir}/sabnzbd/logs";
                unwanted_extensions = "exe, scr, com, bat, cmd, lnk, msi, vbs, ps1";
                action_on_unwanted_extensions = 2;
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
                apiKey = secret "${lib.replaceStrings [ " " ] [ "-" ] (lib.toLower indexer.name)}-api-key";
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
              username = "marcos";
              password = secret "password";
              authenticationRequired = "enabled";
            };
          };
        }))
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
      systemd.services = lib.mkMerge [
        (lib.genAttrs
          (
            apps
            ++ [
              "sabnzbd"
            ]
          )
          (_: {
            unitConfig.RequiresMountsFor = [
              config.nixflix.stateDir
              media
            ];
          })
        )
        (lib.genAttrs seerrApps (_: {
          serviceConfig.BindReadOnlyPaths = [ "${authHosts}:/etc/hosts" ];
        }))
        {
          prowlarr-indexers = {
            wants = [ "easynews-indexer.service" ];
            after = [ "easynews-indexer.service" ];
            script = withoutResponseBody "indexers" {
              "exit \"$RC\"" =
                ''[ "$RC" -eq 0 ] || echo "<4>Some indexers failed to apply; see the errors above."'';
            };
          };
          prowlarr-applications.script = withoutResponseBody "applications" { };
          recyclarr.vpnConfinement = confined;
          sabnzbd-categories = {
            wantedBy = [ "sabnzbd.service" ];
            partOf = [ "sabnzbd.service" ];
          };
          easynews-indexer = {
            description = "Easynews search as a Newznab indexer for Prowlarr";
            wantedBy = [ "multi-user.target" ];
            vpnConfinement = confined;
            enableStrictShellChecks = true;
            serviceConfig = {
              DynamicUser = true;
              Restart = "on-failure";
              RestartSec = "5s";
              LoadCredential = map (name: "${name}:${secretDir}/${name}") [
                "newshosting-username"
                "easynews-password"
                "easynews-api-key"
              ];
            };
            script = ''
              EASYNEWS_USER="$(< "$CREDENTIALS_DIRECTORY/newshosting-username")@newshosting.com"
              EASYNEWS_PASS=$(< "$CREDENTIALS_DIRECTORY/easynews-password")
              NEWZNAB_APIKEY=$(< "$CREDENTIALS_DIRECTORY/easynews-api-key")
              export EASYNEWS_USER EASYNEWS_PASS NEWZNAB_APIKEY
              exec ${
                lib.getExe (pkgs.callPackage ./easynews-indexer.pkg.nix { src = inputs.easynews-indexer; })
              } \
                --bind 127.0.0.1:${toString easynewsPort} --threads 4
            '';
          };
        }
      ];
    };

  host =
    {
      config,
      lib,
      options,
      pkgs,
      ...
    }:
    let
      vpn = config.nixflix.vpn.namespace;
      inherit (config.vpnNamespaces.${vpn}) namespaceAddress bridgeAddress;
      appPort = name: config.nixflix.${name}.config.hostConfig.port;
      secret = name: config.sops.secrets."arr-${name}".path;
      arrUnits = apps ++ [
        "sabnzbd"
        "easynews-indexer"
      ];
      hostUnits = {
        sonarr-api-key = [
          "prometheus-exportarr-sonarr-exporter"
          "seerr"
        ];
        radarr-api-key = [
          "prometheus-exportarr-radarr-exporter"
          "seerr"
        ];
        prowlarr-api-key = [ "prometheus-exportarr-prowlarr-exporter" ];
        seerr-api-key = [ "seerr" ];
      };
      appHeld = [
        "sonarr-api-key"
        "radarr-api-key"
        "prowlarr-api-key"
        "password"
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
        "usenet-crawler-api-key"
      ]
      ++ map (name: "${name}-oidc-client-secret") seerrApps;
      awaitProfile =
        name:
        pkgs.writeShellApplication {
          name = "await-${name}-profile";
          excludeShellChecks = [ "SC2016" ];
          runtimeInputs = [
            pkgs.curl
            pkgs.jaq
          ];
          text = ''
            while (( SECONDS < 180 )); do
              if curl -fsS --max-time 5 -H @<(printf 'X-Api-Key: %s' "$(< ${secret "${name}-api-key"})") \
                http://${namespaceAddress}:${toString (appPort name)}/api/v3/qualityprofile |
                jaq -e --arg profile ${lib.escapeShellArg storageProfile} 'any(.[]; .name == $profile)' > /dev/null; then
                exit 0
              fi
              sleep 5
            done
            echo "${name} has no profile ${storageProfile} after 3 minutes" >&2
            exit 1
          '';
        };
      toApps =
        names: uid:
        ''ct state new oifname "${vpn}-br" meta skuid ${toString uid} tcp dport { ${
          lib.concatMapStringsSep ", " (name: toString (appPort name)) names
        } } accept'';
    in
    {
      imports = [
        namespaced
        postgresql
      ];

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

      users.users.exportarr = {
        isSystemUser = true;
        uid = 357;
        group = "exportarr";
      };
      users.groups.exportarr.gid = 357;
      services.prometheus.exporters = lib.listToAttrs (
        map (
          name:
          lib.nameValuePair "exportarr-${name}" {
            enable = true;
            url = "http://${namespaceAddress}:${toString (appPort name)}";
            apiKeyFile = secret "${name}-api-key";
            environment.INTERFACE = "127.0.0.1";
            port = exporterPorts.${name};
            user = "exportarr";
            group = "exportarr";
          }
        ) apps
      );
      fleet.scrapeTargets = lib.mapAttrs' (
        name: port: lib.nameValuePair "exportarr-${name}" port
      ) exporterPorts;
      fleet.web.apps = lib.mkMerge [
        (lib.genAttrs apps (name: {
          port = appPort name;
          address = namespaceAddress;
        }))
        {
          sabnzbd = {
            inherit (config.nixflix.usenetClients.sabnzbd.settings.misc) port;
            address = namespaceAddress;
          };
          seerr = { inherit (config.nixflix.seerr) port; };
        }
      ];
      fleet.oidc.clients = lib.genAttrs seerrApps (name: {
        client_name = lib.toSentenceCase name;
        token_endpoint_auth_method = "client_secret_post";
        redirect_uris = [ "https://${name}.${domain}/signin-oidc" ];
      });
      vpnNamespaces.${vpn}.allowedEgress = [ bridgeAddress ];
      services.caddy.virtualHosts."*.${domain}".extraConfig = lib.mkBefore ''
        @arr-namespace {
          remote_ip ${namespaceAddress}
          not host auth.${domain}
        }
        handle @arr-namespace {
          abort
        }
      '';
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
            ${toApps seerrApps config.users.users.${config.nixflix.seerr.user}.uid}
            ${toApps apps config.users.users.exportarr.uid}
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
      systemd.services = lib.mkMerge [
        (lib.genAttrs (map (name: "prometheus-exportarr-${name}-exporter") apps) (_: {
          serviceConfig.DynamicUser = false;
        }))
        (lib.genAttrs (map (name: "seerr-${name}") seerrApps) (unit: {
          wantedBy = lib.mkForce [ ];
          restartIfChanged = false;
          startLimitIntervalSec = 3600;
          startLimitBurst = 15;
          serviceConfig = {
            ExecStartPre = lib.getExe (awaitProfile (lib.removePrefix "seerr-" unit));
            RemainAfterExit = lib.mkForce false;
            Restart = "on-failure";
            RestartSec = "30s";
          };
        }))
        {
          seerr.unitConfig.RequiresMountsFor = [ config.nixflix.stateDir ];
        }
      ];
    };
in
{
  flake.modules.nixos.arr = host;
}
