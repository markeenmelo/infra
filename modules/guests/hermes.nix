{
  config,
  inputs,
  lib,
  ...
}:
let
  inherit (config.fleet) domain;
  inherit (config.flake.modules.nixos) minimal;
  bastion = config.fleet.hosts.bastion.tailnetAddress;
  tailnetAddresses = [
    "100.99.65.37"
    "fd7a:115c:a1e0::312c:4126"
  ];
  reaches = [
    "auth"
    "search"
    "fitness"
    "cloud"
    "jobops"
    "recipes"
  ];
  mcp = import ./_mcp.nix { inherit lib domain; };
  # the Radicale home of marcos's OpenCloud account
  calendarHome = "https://cloud.${domain}/caldav/cd645625-c9ea-4677-8d0f-3dbc022bc776/";
  calendarUser = "marcos";
  hostname = "hermes.${domain}";
  oidcScopes = [
    "openid"
    "offline_access"
    "profile"
    "email"
  ];
  tap = "vm-hermes";
  hostAddress = "10.202.0.1";
  guestAddress = "10.202.0.2";
  mac = "02:00:00:00:00:02";
  hostSecrets = "/run/hermes-secrets";
  guestSecrets = "/run/host-secrets";
  uiPort = 9120;
  hermesId = 1100;
  operatorKey = import ../operating/_operator-key.nix;
  bots = [
    "calendar"
    "health"
    "jobs"
  ];
  faces = {
    orchestrator = {
      title = "Atlas";
      description = "The one to talk to: passes work to the other bots and brings back their answers";
    };
    calendar = {
      title = "Tempo";
      description = "Calendar and to-dos";
    };
    health = {
      title = "Basil";
      description = "Meals, recipes, shopping list, grocery prices, food diary and health goals";
    };
    jobs = {
      title = "Scout";
      description = "Job searches, applications, résumés and letters";
    };
  };
  mcpPackages =
    pkgs:
    lib.genAttrs [ "instacart-ca-mcp" "mealie-mcp" "walmart-ca-mcp" ] (
      name: pkgs.callPackage (../../pkgs + "/${name}.nix") { src = inputs.${name}; }
    );

  guest =
    {
      config,
      lib,
      pkgs,
      ...
    }:
    let
      inherit (config.services.hermes-agent) user group;
      hermes = inputs.llm-agents.packages.${pkgs.stdenv.hostPlatform.system}.hermes-agent.override {
        extras = [
          "anthropic"
          "mcp"
        ];
      };
      connector = "hermes-mobile-app-connector";
      connectorPlugin =
        pkgs.runCommand connector { }
          "cp -r ${inputs.hermes-official-plugins}/${connector} $out";
      baikal = "hermes-baikal";
      baikalPlugin = pkgs.runCommand baikal { } "cp -r ${inputs.hermes-baikal} $out";
      claudeProvider = "claude-subscription-directsdk";
      provider = "${claudeProvider}-experimental";
      auxiliary = lib.genAttrs [ "compression" "title_generation" ] (_: {
        inherit provider;
        model = "haiku";
        reasoning_effort = "low";
      });
      searxng = removeAttrs (mcp pkgs).mcpServers.searxng [ "type" ];
      searchOnly = lib.mergeAttrsList [
        searxng
        { tools.include = [ "searxng_web_search" ]; }
      ];
      disabledToolsets = [
        "mobile_device"
        "tts"
      ];
      botConfig =
        {
          model,
          effort,
          toolsets ? [ ],
          disabled ? [ ],
          messages ? false,
          settings ? { },
        }:
        (pkgs.formats.json { }).generate "hermes-bot-config.yaml" (
          lib.mergeAttrsList [
            {
              model = {
                inherit provider;
                default = model;
              };
              inherit auxiliary;
              agent = {
                reasoning_effort = effort;
                bot_mode_protocol = messages;
                disabled_toolsets =
                  disabledToolsets
                  ++ [
                    "browser"
                    "code_execution"
                    "computer_use"
                    "connections"
                    "file"
                  ]
                  ++ disabled;
              };
              platform_toolsets = lib.genAttrs [ "cli" "cron" ] (
                _:
                [
                  "clarify"
                  "memory"
                  "session_search"
                  "todo"
                ]
                ++ toolsets
              );
              stt.enabled = false;
              plugins.enabled = [ connector ];
            }
            settings
          ]
        );
      botConfigs.orchestrator = botConfig {
        model = "sonnet";
        effort = "low";
        messages = true;
        disabled = [
          "cronjob"
          "skills"
          "terminal"
        ];
      };
      botConfigs.calendar = botConfig {
        model = "sonnet";
        effort = "low";
        toolsets = [ "baikal" ];
        disabled = [
          "cronjob"
          "skills"
          "terminal"
        ];
        settings = {
          approvals.tools."baikal_delete_*" = "ask";
          mcp_servers.searxng = searchOnly;
          plugins = {
            enabled = [
              baikal
              connector
            ];
            entries.${baikal}.settings.allow_write = true;
          };
        };
      };
      botConfigs.jobs = botConfig {
        model = "sonnet";
        effort = "medium";
        toolsets = [
          "cronjob"
          "skills"
          "terminal"
        ];
        settings = {
          terminal.env_passthrough = [
            "JOBOPS_URL"
            "JOBOPS_USERNAME"
            "JOBOPS_PASSWORD_BASE64"
          ];
          mcp_servers = {
            inherit searxng;
            jobops.url = "https://jobops.${domain}/ojcp/mcp";
          };
        };
      };
      botConfigs.health = botConfig {
        model = "haiku";
        effort = "high";
        disabled = [
          "cronjob"
          "terminal"
        ];
        settings = {
          compression.threshold_tokens = 80000;
          approvals.tools = lib.genAttrs (
            [
              "mcp__mealie__delete_recipe"
              "mcp__mealie__delete_shopping_list"
            ]
            ++ map (action: "mcp__sparkyfitness__sparky_manage_*(action=${action})") [
              "delete_custom_nutrient"
              "delete_definition"
              "delete_food"
              "delete_meal_plan"
              "delete_medication"
              "delete_photo"
              "delete_workout_*"
              "merge_*"
            ]
          ) (_: "ask");
          mcp_servers = {
            sparkyfitness = {
              url = "https://fitness.${domain}/mcp";
              headers.Authorization = "Bearer \${SPARKYFITNESS_API_KEY}";
            };
            searxng = searchOnly;
            mealie = {
              command = lib.getExe (mcpPackages pkgs).mealie-mcp;
              args = [
                "--preset"
                "default"
              ];
              env = {
                MEALIE_URL = "https://recipes.${domain}";
                MEALIE_API_TOKEN = "\${MEALIE_API_TOKEN}";
              };
            };
            walmart = {
              command = lib.getExe (mcpPackages pkgs).walmart-ca-mcp;
              env.WALMART_PROFILE_DIR = "${config.services.hermes-agent.stateDir}/walmart";
              tools.include = [
                "search_products"
                "get_product_details"
                "get_flyer"
                "session_status"
              ];
            };
            instacart = {
              command = lib.getExe (mcpPackages pkgs).instacart-ca-mcp;
              env.INSTACART_PROFILE_DIR = "/tmp/instacart";
              tools.include = [
                "instacart_stores"
                "instacart_categories"
                "instacart_browse"
                "instacart_search"
                "instacart_compare"
                "instacart_deals"
              ];
            };
          };
        };
      };
      avatars = pkgs.runCommand "hermes-avatars" { nativeBuildInputs = [ pkgs.librsvg ]; } (
        "mkdir $out\n"
        + lib.concatMapStrings (bot: ''
          rsvg-convert --width 512 ${../../assets + "/hermes-${bot}.svg"} --output $out/${bot}.png
        '') (lib.attrNames faces)
      );
      profileFaces = lib.mapAttrs (_: face: {
        inherit (face) description;
        ui_meta.hermes-bots = { inherit (face) title; };
      }) faces;
      catalogSha = lib.removePrefix "sha: " (
        lib.findFirst (lib.hasPrefix "sha: ") "" (
          lib.splitString "\n" (
            builtins.readFile "${inputs.hermes-agent}/plugin-catalog/${claudeProvider}.yaml"
          )
        )
      );
    in
    {
      imports = [
        inputs.hermes-agent.nixosModules.default
        minimal
        (import ./_microvm-guest.nix {
          inherit
            tap
            mac
            hostSecrets
            guestSecrets
            hostAddress
            guestAddress
            ;
        })
      ];
      assertions = [
        {
          assertion = (lib.importJSON ../../.tack/pins.lock.json).hermes-official-plugins.rev == catalogSha;
          message = "the hermes-agent pin's catalog moved ${claudeProvider} to ${catalogSha}: read its code and ${connector}'s at that commit as .claude/skills/guests/hermes.md asks, then set ?rev=${catalogSha} on hermes-official-plugins in .tack/pins.toml and run `nix run .#tack -- update hermes-official-plugins`";
        }
      ];
      time.timeZone = "America/Toronto";
      microvm = {
        mem = 8192;
        volumes = [
          {
            image = "state.img";
            label = "state";
            mountPoint = "/var/lib";
            size = 8 * 1024;
          }
        ];
      };
      systemd.network.links."10-uplink" = {
        matchConfig.MACAddress = mac;
        linkConfig.Name = "uplink";
      };
      systemd.network.networks."10-uplink".matchConfig.Name = "uplink";
      networking.firewall.interfaces.uplink.allowedTCPPorts = [ uiPort ];
      networking.hosts.${bastion} = map (app: "${app}.${domain}") reaches;
      services.openssh.settings.AllowUsers = [ user ];
      users.users.${user} = {
        uid = hermesId;
        openssh.authorizedKeys.keys = [ operatorKey ];
      };
      users.groups.${group}.gid = hermesId;

      programs.xfconf.enable = true;
      fonts.enableDefaultPackages = true;

      services.hermes-agent = {
        enable = true;
        addToSystemPackages = true;
        # shortcut: upstream's module renders config.yaml with its own package's hermesVenv, which llm-agents' lacks; drop the attribute once llm-agents exposes one
        package = lib.extendDerivation true {
          hermesVenv = pkgs.writeShellScriptBin "python3" ''
            export PYTHONPATH=${hermes.unwrapped}/${hermes.unwrapped.python.sitePackages}
            exec ${hermes.pythonEnv}/bin/python3 "$@"
          '';
        } hermes;
        mcpServers = { inherit searxng; };
        extraPackages = [
          pkgs.curl
          pkgs.jq
          pkgs.tigervnc
          pkgs.xfwm4
          pkgs.xfce4-panel
          pkgs.xfdesktop
          pkgs.xfce4-settings
          pkgs.dbus
          pkgs.xauth
          pkgs.xdpyinfo
          pkgs.xprop
          pkgs.xset
          pkgs.setxkbmap
        ];
        extraPlugins = [ connectorPlugin ];
        settings = {
          model = {
            inherit provider;
            default = "sonnet";
          };
          inherit auxiliary;
          gateway.multiplex_profiles = true;
          webapp = {
            enabled = true;
            host = guestAddress;
            port = uiPort;
            public_url = "https://${hostname}";
          };
          browser = {
            executable_path = lib.getExe pkgs.chromium;
            user_data_dir = "${config.services.hermes-agent.stateDir}/browser";
            # shortcut: only the HTTP cache is kept off state.img; site storage still grows there, move the profile to its own volume if `df /var/lib` shows it filling
            chromium_args = [
              "--disk-cache-dir=/tmp/chromium-cache"
              "--disk-cache-size=268435456"
            ];
          };
          agent = {
            reasoning_effort = "medium";
            bot_mode_protocol = false;
            disabled_toolsets = disabledToolsets;
          };
          stt.enabled = false;
          plugins.enabled = [ connector ];
          dashboard = {
            trusted_proxies = [ hostAddress ];
            oauth = {
              provider = "self-hosted";
              self_hosted = {
                issuer = "https://auth.${domain}";
                client_id = "hermes";
                scopes = lib.concatStringsSep " " oidcScopes;
              };
            };
          };
        };
      };
      systemd.services.hermes-agent = {
        wants = [ "network-online.target" ];
        after = [ "network-online.target" ];
        unitConfig.RequiresMountsFor = guestSecrets;
        environment = lib.mergeAttrsList [
          (import ./_claude-privacy.nix)
          {
            DISABLE_UPDATES = "1";
            DISABLE_AUTOUPDATER = "1";
            CLAUDE_SUBSCRIPTION_DIRECTSDK_COMMAND =
              lib.getExe
                inputs.llm-agents.packages.${pkgs.stdenv.hostPlatform.system}.claude-code;
          }
        ];
        serviceConfig = {
          EnvironmentFile = "${guestSecrets}/env";
          LoadCredential = map (bot: "${bot}-env:${guestSecrets}/${bot}-env") bots;
        };
        # shortcut: Hermes imports a provider plugin from a copy it moves into place, and moving a copy of a read-only store tree fails with EACCES, so the plugin is copied writable here; list it in extraPlugins once upstream's providers/plugin_reload.py makes its snapshot writable
        preStart = ''
          home=${config.services.hermes-agent.stateDir}/.hermes
          installProvider() {
            rm -rf "$1/plugins/model-providers"
            mkdir -p "$1/plugins/model-providers"
            cp -r --no-preserve=mode ${inputs.hermes-official-plugins}/${claudeProvider} "$1/plugins/model-providers"
          }
          installFace() {
            install -D -m 0600 "${avatars}/$2.png" "$1/assets/avatar.png"
            [ -s "$1/profile.yaml" ] || echo '{}' > "$1/profile.yaml"
            face=${
              (pkgs.formats.json { }).generate "hermes-faces.json" profileFaces
            } bot=$2 ${lib.getExe pkgs.yq-go} --inplace \
              '. *= load(strenv(face))[strenv(bot)]' "$1/profile.yaml"
          }
          installProvider "$home"
          ${lib.concatMapStrings (bot: ''
            profile=$home/profiles/${bot}
            mkdir -p "$profile"/{cron,sessions,logs,memories}
            installProvider "$profile"
            installFace "$profile" ${bot}
            ln -sfn ${connectorPlugin} "$profile/plugins/${connector}"
            install -m 0600 ${botConfigs.${bot}} "$profile/config.yaml"
            install -m 0600 ${../../assets + "/hermes-${bot}-soul.md"} "$profile/SOUL.md"
            ${lib.optionalString (lib.elem bot bots) ''
              ln -sfn "$CREDENTIALS_DIRECTORY/${bot}-env" "$profile/.env"
            ''}
          '') (lib.attrNames botConfigs)}
          ln -sfn ${baikalPlugin} "$home/profiles/calendar/plugins/${baikal}"
          install -D -m 0600 ${../../assets/hermes-jobops-skill.md} "$home/profiles/jobs/skills/productivity/jobops/SKILL.md"
        '';
      };
      # shortcut: upstream activation chowns before userborn creates the user, drop when it chowns in a unit after userborn
      systemd.services.hermes-config-owner = {
        requiredBy = [ "hermes-agent.service" ];
        before = [ "hermes-agent.service" ];
        serviceConfig = {
          Type = "oneshot";
          ExecStart = "${lib.getExe' pkgs.coreutils "chown"} --no-dereference ${user}:${group} ${config.services.hermes-agent.stateDir}/.hermes/config.yaml";
          ProtectSystem = "strict";
          ReadWritePaths = [ config.services.hermes-agent.stateDir ];
          ProtectHome = true;
          PrivateTmp = true;
          PrivateDevices = true;
          ProtectKernelTunables = true;
          ProtectControlGroups = true;
          CapabilityBoundingSet = [
            "CAP_CHOWN"
            "CAP_DAC_READ_SEARCH"
          ];
        };
      };
    };
in
{
  config.flake.checks.${config.fleet.hosts.bastion.system} =
    mcpPackages config.flake.nixosConfigurations.bastion.pkgs;

  config.flake.modules.nixos.hermes =
    {
      config,
      lib,
      pkgs,
      ...
    }:
    let
      install = lib.getExe' pkgs.coreutils "install";
      secret = name: config.sops.secrets."hermes-${name}".path;
      restartUnits = [
        "microvm-virtiofsd@hermes.service"
        "microvm@hermes.service"
      ];
    in
    {
      imports = [
        (import ./_microvm-host.nix {
          inherit inputs tap hostAddress;
          name = "hermes";
        })
      ];
      fleet.web.clients.hermes-guest = {
        addresses = tailnetAddresses;
        apps = reaches;
        paths.cloud = [
          "/caldav/*"
          "/.well-known/caldav"
        ];
      };

      microvm.vms.hermes = {
        config = guest;
        restartIfChanged = true;
      };

      sops = {
        secrets = {
          hermes-claude-token = {
            key = "agents/claude-token";
            sopsFile = ../../secrets/shared/agents.yaml;
          };
          hermes-tailscale-auth-key.key = "hermes/tailscale-auth-key";
          hermes-caldav-token.key = "hermes/caldav-token";
          hermes-blackboard-ical-url.key = "hermes/blackboard-ical-url";
          hermes-sparkyfitness-key.key = "agents/sparkyfitness-key";
          hermes-mealie-token.key = "hermes/mealie-token";
          hermes-jobops-password.key = "hermes/jobops-password-base64";
        };
        templates.hermes-calendar-env = {
          content = ''
            BAIKAL_CALDAV_URL=${calendarHome}
            BAIKAL_USERNAME=${calendarUser}
            BAIKAL_PASSWORD=${config.sops.placeholder.hermes-caldav-token}
          '';
          inherit restartUnits;
        };
        templates.hermes-health-env = {
          content = ''
            SPARKYFITNESS_API_KEY=${config.sops.placeholder.hermes-sparkyfitness-key}
            MEALIE_API_TOKEN=${config.sops.placeholder.hermes-mealie-token}
          '';
          inherit restartUnits;
        };
        templates.hermes-jobs-env = {
          content = ''
            JOBOPS_URL=https://jobops.${domain}
            JOBOPS_USERNAME=marcos
            JOBOPS_PASSWORD_BASE64=${config.sops.placeholder.hermes-jobops-password}
          '';
          inherit restartUnits;
        };
        templates.hermes-env = {
          content = ''
            CLAUDE_CODE_OAUTH_TOKEN=${config.sops.placeholder.hermes-claude-token}
          '';
          inherit restartUnits;
        };
      };
      systemd.services = {
        "microvm-virtiofsd@hermes".serviceConfig = {
          RuntimeDirectory = baseNameOf hostSecrets;
          ExecStartPre = [
            "${install} -m 0400 ${secret "tailscale-auth-key"} ${hostSecrets}/tailscale-auth-key"
            "${install} -m 0400 ${config.sops.templates.hermes-env.path} ${hostSecrets}/env"
          ]
          ++ map (
            bot:
            "${install} -m 0400 ${config.sops.templates."hermes-${bot}-env".path} ${hostSecrets}/${bot}-env"
          ) bots;
        };
        hermes-college-calendar = {
          description = "Copy the Blackboard calendar feed over the College calendar";
          startAt = "hourly";
          wants = [ "network-online.target" ];
          after = [ "network-online.target" ];
          path = [ pkgs.curl ];
          serviceConfig = {
            Type = "oneshot";
            DynamicUser = true;
            RuntimeDirectory = "hermes-college-calendar";
            StateDirectory = "hermes-college-calendar";
            LoadCredential = [
              "feed-url:${secret "blackboard-ical-url"}"
              "caldav-token:${secret "caldav-token"}"
            ];
          };
          enableStrictShellChecks = true;
          script = ''
            feed=$RUNTIME_DIRECTORY/feed.ics
            curl --fail --silent --show-error --max-time 120 --retry 3 --output "$feed" \
              --config <(printf 'url = "%s"\n' "$(< "$CREDENTIALS_DIRECTORY/feed-url")")
            if [ "$(head -c 15 "$feed")" != BEGIN:VCALENDAR ]; then
              echo "the feed did not return a calendar, so the College calendar is left as it was" >&2
              exit 1
            fi
            dav() {
              curl --fail --silent --show-error --max-time 60 --output /dev/null \
                --config <(printf 'user = "${calendarUser}:%s"\n' "$(< "$CREDENTIALS_DIRECTORY/caldav-token")") \
                "$@" ${calendarHome}college/
            }
            sum=$(sed '/^DTSTAMP/d' "$feed" | sha256sum)
            if [ -e "$STATE_DIRECTORY/sum" ] && [ "$sum" = "$(< "$STATE_DIRECTORY/sum")" ] \
              && dav --request PROPFIND --header 'Depth: 0'; then
              exit 0
            fi
            dav --request PUT --header 'Content-Type: text/calendar' --data-binary @"$feed"
            dav --request PROPPATCH --header 'Content-Type: application/xml' \
              --data '<propertyupdate xmlns="DAV:"><set><prop><displayname>College</displayname></prop></set></propertyupdate>'
            printf %s "$sum" > "$STATE_DIRECTORY/sum"
          '';
        };
      };
      preservation.preserveAt."/persist".directories = [
        (import ../hosts/_private-state.nix "hermes-college-calendar")
      ];

      fleet.web.apps.hermes = {
        port = uiPort;
        address = guestAddress;
      };
      fleet.oidc.clients.hermes = {
        client_name = "Hermes";
        public = true;
        people = [ "marcos" ];
        redirect_uris = [ "https://${hostname}/auth/callback" ];
        scopes = oidcScopes;
        grant_types = [
          "authorization_code"
          "refresh_token"
        ];
        lifespan = "sync";
      };
      fleet.loopbackGuards.hermes = {
        interface = tap;
        ports = [ uiPort ];
        users = [ config.services.caddy.user ];
      };
    };
}
