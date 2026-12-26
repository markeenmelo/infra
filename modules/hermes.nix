{
  config,
  inputs,
  lib,
  ...
}:
let
  inherit (config.fleet) domain;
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
  operatorKey = import ./_operator-key.nix;
  mealieMcp = pkgs: pkgs.callPackage ../pkgs/mealie-mcp.nix { src = inputs.mealie-mcp; };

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
      claudeProvider = "claude-subscription-directsdk";
      provider = "${claudeProvider}-experimental";
      auxiliary = lib.genAttrs [ "compression" "title_generation" ] (_: {
        inherit provider;
        model = "haiku";
        reasoning_effort = "low";
      });
      searxng = removeAttrs (mcp pkgs).mcpServers.searxng [ "type" ];
      sparkyfitness = {
        url = "https://fitness.${domain}/mcp";
        headers.Authorization = "Bearer \${SPARKYFITNESS_API_KEY}";
      };
      disabledToolsets = [
        "mobile_device"
        "tts"
      ];
      sparkyWrites = [
        "mcp__sparkyfitness__sparky_manage_*"
        "mcp__sparkyfitness__sparky_log_food_photo"
        "mcp__sparkyfitness__sparky_food_assistant_state"
        "mcp__sparkyfitness__sparky_sync_providers"
      ];
      healthConfig = (pkgs.formats.json { }).generate "hermes-health-config.yaml" {
        model = {
          inherit provider;
          default = "haiku";
        };
        inherit auxiliary;
        agent = {
          reasoning_effort = "high";
          disabled_toolsets = disabledToolsets ++ [
            "browser"
            "code_execution"
            "computer_use"
            "connections"
            "cronjob"
            "file"
            "terminal"
          ];
        };
        platform_toolsets = lib.genAttrs [ "cli" "cron" ] (_: [
          "clarify"
          "memory"
          "session_search"
          "todo"
        ]);
        compression.threshold_tokens = 80000;
        stt.enabled = false;
        approvals.tools = lib.genAttrs (
          sparkyWrites
          ++ [
            "mcp__mealie__delete_recipe"
            "mcp__mealie__delete_shopping_list"
            "mcp__mealie__import_recipe_from_url"
            "mcp__mealie__update_recipe"
          ]
        ) (_: "ask");
        mcp_servers = {
          inherit sparkyfitness;
          searxng = lib.mergeAttrsList [
            searxng
            { tools.include = [ "searxng_web_search" ]; }
          ];
          mealie = {
            command = lib.getExe (mealieMcp pkgs);
            args = [
              "--preset"
              "default"
            ];
            env = {
              MEALIE_URL = "https://recipes.${domain}";
              MEALIE_API_TOKEN = "\${MEALIE_API_TOKEN}";
            };
          };
        };
      };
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
          assertion = (lib.importJSON ../.tack/pins.lock.json).hermes-official-plugins.rev == catalogSha;
          message = "the hermes-agent pin's catalog moved ${claudeProvider} to ${catalogSha}: read its code and ${connector}'s at that commit as .claude/skills/guests/hermes.md asks, then set ?rev=${catalogSha} on hermes-official-plugins in .tack/pins.toml and run `nix run .#tack -- update hermes-official-plugins`";
        }
      ];
      microvm = {
        mem = 6144;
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
        mcpServers = {
          inherit searxng sparkyfitness;
          jobops.url = "https://jobops.${domain}/ojcp/mcp";
        };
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
        hermesHomeFiles."skills/productivity/jobops/SKILL.md" = ../assets/hermes-jobops-skill.md;
        extraPlugins = [
          (pkgs.runCommand "hermes-baikal" { } "cp -r ${inputs.hermes-baikal} $out")
          (pkgs.runCommand connector { } "cp -r ${inputs.hermes-official-plugins}/${connector} $out")
        ];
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
            disabled_toolsets = disabledToolsets;
          };
          stt.enabled = false;
          approvals.tools = lib.genAttrs (
            sparkyWrites
            ++ [
              "baikal_create_*"
              "baikal_update_*"
              "baikal_complete_*"
              "baikal_delete_*"
            ]
          ) (_: "ask");
          plugins = {
            enabled = [
              "hermes-baikal"
              connector
            ];
            entries.hermes-baikal.settings.allow_write = true;
          };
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
            BAIKAL_CALDAV_URL = calendarHome;
            BAIKAL_USERNAME = calendarUser;
            JOBOPS_URL = "https://jobops.${domain}";
            JOBOPS_USERNAME = "marcos";
            DISABLE_UPDATES = "1";
            DISABLE_AUTOUPDATER = "1";
            CLAUDE_SUBSCRIPTION_DIRECTSDK_COMMAND =
              lib.getExe
                inputs.llm-agents.packages.${pkgs.stdenv.hostPlatform.system}.claude-code;
          }
        ];
        serviceConfig = {
          EnvironmentFile = "${guestSecrets}/env";
          LoadCredential = [ "health-env:${guestSecrets}/health-env" ];
        };
        # shortcut: Hermes imports a provider plugin from a copy it moves into place, and moving a copy of a read-only store tree fails with EACCES, so the plugin is copied writable here; list it in extraPlugins once upstream's providers/plugin_reload.py makes its snapshot writable
        preStart = ''
          home=${config.services.hermes-agent.stateDir}/.hermes
          health=$home/profiles/health
          mkdir -p "$health"/{cron,sessions,logs,memories}
          for providers in "$home" "$health"; do
            providers=$providers/plugins/model-providers
            rm -rf "$providers"
            mkdir -p "$providers"
            cp -r --no-preserve=mode ${inputs.hermes-official-plugins}/${claudeProvider} "$providers"
          done
          install -m 0600 ${healthConfig} "$health/config.yaml"
          install -m 0600 ${../assets/hermes-health-soul.md} "$health/SOUL.md"
          ln -sfn "$CREDENTIALS_DIRECTORY/health-env" "$health/.env"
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
  config.flake.checks.${config.fleet.hosts.bastion.system}.mealie-mcp =
    mealieMcp config.flake.nixosConfigurations.bastion.pkgs;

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
            sopsFile = ../secrets/shared/agents.yaml;
          };
          hermes-tailscale-auth-key.key = "hermes/tailscale-auth-key";
          hermes-caldav-token.key = "hermes/caldav-token";
          hermes-blackboard-ical-url.key = "hermes/blackboard-ical-url";
          hermes-sparkyfitness-key.key = "agents/sparkyfitness-key";
          hermes-mealie-token.key = "hermes/mealie-token";
          hermes-jobops-password.key = "hermes/jobops-password-base64";
        };
        templates.hermes-health-env = {
          content = ''
            SPARKYFITNESS_API_KEY=${config.sops.placeholder.hermes-sparkyfitness-key}
            MEALIE_API_TOKEN=${config.sops.placeholder.hermes-mealie-token}
          '';
          inherit restartUnits;
        };
        templates.hermes-env = {
          content = ''
            SPARKYFITNESS_API_KEY=${config.sops.placeholder.hermes-sparkyfitness-key}
            JOBOPS_PASSWORD_BASE64=${config.sops.placeholder.hermes-jobops-password}
            BAIKAL_PASSWORD=${config.sops.placeholder.hermes-caldav-token}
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
            "${install} -m 0400 ${config.sops.templates.hermes-health-env.path} ${hostSecrets}/health-env"
          ];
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
        {
          directory = "/var/lib/private/hermes-college-calendar";
          configureParent = true;
          parent.mode = "0700";
        }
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
