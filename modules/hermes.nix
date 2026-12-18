{
  config,
  inputs,
  lib,
  ...
}:
let
  inherit (config.fleet) domain;
  bastion = config.fleet.hosts.bastion.tailnetAddress;
  mcp = import ./_mcp.nix { inherit lib domain; };
  # the Radicale home of marcos's OpenCloud account
  calendarHome = "https://cloud.${domain}/caldav/cd645625-c9ea-4677-8d0f-3dbc022bc776/";
  calendarUser = "marcos";
  hostname = "hermes.${domain}";
  tap = "vm-hermes";
  hostAddress = "10.202.0.1";
  guestAddress = "10.202.0.2";
  mac = "02:00:00:00:00:02";
  hostSecrets = "/run/hermes-secrets";
  guestSecrets = "/run/host-secrets";
  uiPort = 9120;
  hermesId = 1100;
  operatorKey = import ./_operator-key.nix;
  providerKeys = lib.getAttrs [
    "zai-api-key"
    "kimi-api-key"
    "minimax-api-key"
  ] (import ./_agent-keys.nix);

  guest =
    {
      config,
      lib,
      pkgs,
      ...
    }:
    let
      inherit (config.services.hermes-agent) user group;
      connector = "hermes-mobile-app-connector";
      catalogSha = lib.removePrefix "sha: " (
        lib.findFirst (lib.hasPrefix "sha: ") "" (
          lib.splitString "\n" (builtins.readFile "${inputs.hermes-agent}/plugin-catalog/${connector}.yaml")
        )
      );
    in
    {
      imports = [ inputs.hermes-agent.nixosModules.default ];
      assertions = [
        {
          assertion = (lib.importJSON ../.tack/pins.lock.json).hermes-official-plugins.rev == catalogSha;
          message = "the hermes-agent pin's catalog moved ${connector} to ${catalogSha}: read its code there as .claude/skills/guests/hermes.md asks, then set ?rev=${catalogSha} on hermes-official-plugins in .tack/pins.toml and run `nix run .#tack -- update hermes-official-plugins`";
        }
      ];
      system.stateVersion = "26.05";
      microvm = {
        hypervisor = "cloud-hypervisor";
        balloon = true;
        interfaces = [
          {
            type = "tap";
            id = tap;
            inherit mac;
          }
        ];
        vcpu = 2;
        mem = 6144;
        shares = [
          {
            proto = "virtiofs";
            tag = "secrets";
            source = hostSecrets;
            mountPoint = guestSecrets;
            readOnly = true;
          }
        ];
        volumes = [
          {
            image = "state.img";
            label = "state";
            mountPoint = "/var/lib";
            size = 8 * 1024;
          }
        ];
      };
      fileSystems = {
        "/var/lib".neededForBoot = true;
        ${guestSecrets}.options = [
          "nosuid"
          "nodev"
          "noexec"
        ];
      };
      services.journald.settings.Journal.ForwardToConsole = false;
      zramSwap.enable = true;
      users = {
        mutableUsers = false;
        allowNoPasswordLogin = true;
      };
      system.etc.overlay.enable = true;
      services.userborn = {
        enable = true;
        passwordFilesLocation = "/var/lib/accounts";
        importLegacyState = false;
      };

      networking.useDHCP = false;
      # the tailnet's global resolvers, as in opentofu/tailscale
      networking.nameservers = [
        "76.76.2.2"
        "76.76.10.2"
      ];
      systemd.network.links."10-uplink" = {
        matchConfig.MACAddress = mac;
        linkConfig.Name = "uplink";
      };
      systemd.network.networks."10-uplink" = {
        matchConfig.Name = "uplink";
        address = [ "${guestAddress}/24" ];
        gateway = [ hostAddress ];
        networkConfig = {
          IPv6AcceptRA = false;
          LinkLocalAddressing = "no";
        };
      };
      networking.firewall.interfaces.uplink.allowedTCPPorts = [ uiPort ];
      networking.firewall.interfaces.${config.services.tailscale.interfaceName}.allowedTCPPorts =
        config.services.openssh.ports;

      services.tailscale = {
        enable = true;
        openFirewall = true;
        authKeyFile = "${guestSecrets}/tailscale-auth-key";
        disableTaildrop = true;
        extraUpFlags = [
          "--reset"
          "--accept-dns=false"
        ];
      };
      systemd.services.tailscaled-autoconnect.unitConfig.RequiresMountsFor = guestSecrets;
      # shortcut: the guest reaches these on bastion's 443, which serves every LAN-proxy app; move them to a port serving only these once agentsGrafanaPort is renamed to serve them all
      networking.hosts.${bastion} = map (app: "${app}.${domain}") [
        "grafana"
        "search"
        "fitness"
        "cloud"
      ];

      services.openssh = {
        enable = true;
        openFirewall = false;
        authorizedKeysInHomedir = false;
        settings = {
          PasswordAuthentication = false;
          KbdInteractiveAuthentication = false;
          PermitRootLogin = "no";
          AllowUsers = [ user ];
        };
        hostKeys = [
          {
            path = "/var/lib/ssh/ssh_host_ed25519_key";
            type = "ed25519";
          }
        ];
      };
      users.users.${user} = {
        uid = hermesId;
        openssh.authorizedKeys.keys = [ operatorKey ];
      };
      users.groups.${group}.gid = hermesId;

      services.hermes-agent = {
        enable = true;
        addToSystemPackages = true;
        # shortcut: upstream's flake stamps 0.0.0, which fails every plugin's requires_hermes; drop `version` once the flake stamps its release
        package = inputs.hermes-agent.packages.${pkgs.stdenv.hostPlatform.system}.default.override {
          version = "0.23.6";
          defaultDependencyGroups = [
            "anthropic"
            "edge-tts"
            "exa"
            "firecrawl"
            "parallel-web"
            "tts-premium"
            "voice"
          ];
        };
        mcpServers = lib.mapAttrs (_: server: removeAttrs server [ "type" ]) (mcp pkgs).mcpServers // {
          sparkyfitness = {
            command = lib.getExe pkgs.mcp-proxy;
            args = [
              "--transport"
              "streamablehttp"
              "https://fitness.${domain}/mcp"
            ];
            env.API_ACCESS_TOKEN = "\${SPARKYFITNESS_API_KEY}";
          };
        };
        extraPlugins = [
          (pkgs.runCommand "hermes-baikal" { } "cp -r ${inputs.hermes-baikal} $out")
          (pkgs.runCommand connector { } "cp -r ${inputs.hermes-official-plugins}/${connector} $out")
        ];
        settings = {
          model = {
            provider = "openai-codex";
            default = "gpt-6.2-sol";
          };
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
          agent.disabled_toolsets = [ "mobile_device" ];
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
              };
            };
          };
        };
      };
      systemd.services.hermes-agent = {
        wants = [ "network-online.target" ];
        after = [ "network-online.target" ];
        unitConfig.RequiresMountsFor = guestSecrets;
        environment = {
          BAIKAL_CALDAV_URL = calendarHome;
          BAIKAL_USERNAME = calendarUser;
        };
        serviceConfig.EnvironmentFile = "${guestSecrets}/env";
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
    in
    {
      imports = [ inputs.microvm.nixosModules.host ];

      microvm.host.installCommand = false;
      boot.kernel.sysctl."net.ipv4.conf.all.forwarding" = lib.mkDefault true;
      systemd.network.networks."20-hermes" = {
        matchConfig.Name = tap;
        address = [ "${hostAddress}/24" ];
        networkConfig = {
          IPv6AcceptRA = false;
          LinkLocalAddressing = "no";
        };
        linkConfig.RequiredForOnline = "no";
      };
      networking.nftables.tables.hermes = {
        family = "inet";
        content = ''
          chain input {
            type filter hook input priority -10; policy accept;
            iifname "${tap}" ct state established,related accept
            iifname "${tap}" drop
          }
          chain forward {
            type filter hook forward priority -10; policy accept;
            iifname "${tap}" meta nfproto ipv6 drop
            oifname "${tap}" ct state new drop
            iifname "${tap}" ip daddr { ${
              lib.concatStringsSep ", " (
                lib.sort lib.lessThan (import ./_private-ranges.nix ++ [ "127.0.0.0/8" ])
              )
            } } drop
            iifname "${tap}" oifname "${config.services.tailscale.interfaceName}" drop
          }
          chain postrouting {
            type nat hook postrouting priority srcnat; policy accept;
            iifname "${tap}" masquerade
          }
        '';
      };

      microvm.vms.hermes = {
        config = guest;
        restartIfChanged = true;
      };

      sops = {
        secrets =
          lib.mapAttrs' (
            name: _:
            lib.nameValuePair "hermes-${name}" {
              key = "agents/${name}";
              sopsFile = ../secrets/shared/agents.yaml;
            }
          ) providerKeys
          // {
            hermes-tailscale-auth-key.key = "hermes/tailscale-auth-key";
            hermes-caldav-token.key = "hermes/caldav-token";
            hermes-blackboard-ical-url.key = "hermes/blackboard-ical-url";
            hermes-grafana-token.key = "agents/grafana-token";
            hermes-sparkyfitness-key.key = "agents/sparkyfitness-key";
            hermes-github-token = {
              key = "agents/github-token";
              sopsFile = ../secrets/shared/agents.yaml;
            };
          };
        templates.hermes-env = {
          content = ''
            GRAFANA_SERVICE_ACCOUNT_TOKEN=${config.sops.placeholder.hermes-grafana-token}
            GITHUB_PERSONAL_ACCESS_TOKEN=${config.sops.placeholder.hermes-github-token}
            SPARKYFITNESS_API_KEY=${config.sops.placeholder.hermes-sparkyfitness-key}
            BAIKAL_PASSWORD=${config.sops.placeholder.hermes-caldav-token}
            ${lib.concatStrings (
              lib.mapAttrsToList (
                name: variable: "${variable}=${config.sops.placeholder."hermes-${name}"}\n"
              ) providerKeys
            )}'';
          restartUnits = [
            "microvm-virtiofsd@hermes.service"
            "microvm@hermes.service"
          ];
        };
      };
      systemd.services = {
        "microvm-virtiofsd@hermes".serviceConfig = {
          RuntimeDirectory = baseNameOf hostSecrets;
          ExecStartPre = [
            "${install} -m 0400 ${secret "tailscale-auth-key"} ${hostSecrets}/tailscale-auth-key"
            "${install} -m 0400 ${config.sops.templates.hermes-env.path} ${hostSecrets}/env"
          ];
        };
        "microvm@hermes" = {
          requires = [
            "install-microvm-hermes.service"
            "nftables.service"
          ];
          after = [ "nftables.service" ];
          serviceConfig = {
            CPUWeight = 50;
            UMask = "0077";
          };
        };
        hermes-state = {
          description = "Create the hermes MicroVM's state directory on its dataset";
          requiredBy = [ "install-microvm-hermes.service" ];
          before = [ "install-microvm-hermes.service" ];
          unitConfig.RequiresMountsFor = config.microvm.stateDir;
          restartIfChanged = false;
          serviceConfig = {
            Type = "oneshot";
            RemainAfterExit = true;
            ExecStart = "${lib.getExe' config.systemd.package "systemd-tmpfiles"} --create --prefix=${config.microvm.stateDir}/hermes";
          };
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

      fleet.web.apps.hermes = {
        port = uiPort;
        address = guestAddress;
      };
      fleet.oidc.clients.hermes = {
        client_name = "Hermes";
        public = true;
        people = [ "marcos" ];
        redirect_uris = [ "https://${hostname}/auth/callback" ];
      };
      fleet.loopbackGuards.hermes = {
        interface = tap;
        ports = [ uiPort ];
        users = [ config.services.caddy.user ];
      };
    };
}
