{
  config,
  inputs,
  lib,
  ...
}:
let
  paseoPort = config.fleet.paseoPort;
  grafanaPort = config.fleet.agentsGrafanaPort;
  bastion = config.fleet.hosts.bastion.tailnetAddress;
  inherit (config.fleet) domain;
  grafana = "grafana.${domain}";
  forge = "git.${domain}";
  search = "search.${domain}";
  inherit (config.flake.modules.nixos)
    claude-agent
    cursor
    git
    home-manager
    rex
    ;
  hm = config.flake.modules.homeManager;
  tap = "vm-agents";
  hostAddress = "10.201.0.1";
  guestAddress = "10.201.0.2";
  mac = "02:00:00:00:00:01";
  hostSecrets = "/run/agents-secrets";
  guestSecrets = "/run/host-secrets";
  storeImage = "store.img";
  agentUid = 1000;
  sharedKeys = import ./_agent-keys.nix;
  betterPaseo = pkgs: pkgs.callPackage ../pkgs/better-paseo.nix { src = inputs.better-paseo; };
  tokenVariables = lib.mergeAttrsList [
    sharedKeys
    {
      # tack takes its GitHub token from GITHUB_TOKEN
      github-token = [
        sharedKeys.github-token
        "GITHUB_TOKEN"
      ];
      paseo-password = "PASEO_PASSWORD";
      grafana-token = "GRAFANA_SERVICE_ACCOUNT_TOKEN";
      forgejo-token = "FORGEJO_TOKEN";
    }
  ];

  guest =
    {
      config,
      lib,
      pkgs,
      ...
    }:
    let
      teaLogin = "tea-login";
      forTokens =
        line:
        lib.concatStrings (
          lib.mapAttrsToList (file: variable: ''
            if [ -r ${guestSecrets}/${file} ]; then
              ${lib.concatMapStringsSep "\n" (name: line name "$(cat ${guestSecrets}/${file})") (
                lib.toList variable
              )}
            fi
          '') tokenVariables
        );
    in
    {
      imports = [
        home-manager
        "${inputs.paseo}/nix/module.nix"
        claude-agent
        cursor
        git
        rex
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
        mem = 8192;
        shares = [
          {
            proto = "virtiofs";
            tag = "secrets";
            source = hostSecrets;
            mountPoint = guestSecrets;
            readOnly = true;
          }
        ];
        writableStoreOverlay = "/nix/.rw-store";
        volumes = [
          {
            image = storeImage;
            label = "store";
            mountPoint = config.microvm.writableStoreOverlay;
            size = 64 * 1024;
          }
          {
            image = "state.img";
            label = "state";
            mountPoint = "/var/lib";
            size = 1024;
          }
          {
            image = "home.img";
            label = "home";
            mountPoint = "/home";
            size = 16 * 1024;
          }
        ];
      };
      fileSystems = lib.mkMerge [
        (lib.genAttrs [ "/var/lib" "/home" ] (_: {
          neededForBoot = true;
        }))
        {
          ${guestSecrets}.options = [
            "nosuid"
            "nodev"
            "noexec"
          ];
        }
      ];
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
      systemd.network.networks."10-uplink" = {
        matchConfig.MACAddress = mac;
        address = [ "${guestAddress}/24" ];
        gateway = [ hostAddress ];
        networkConfig = {
          IPv6AcceptRA = false;
          LinkLocalAddressing = "no";
        };
      };
      networking.firewall.enable = true;
      # shortcut: the guest reaches the forge and SearXNG on bastion's 443, move them to the agents port once agentsGrafanaPort is renamed to serve them all
      networking.hosts.${bastion} = [
        grafana
        forge
        search
      ];
      networking.firewall.interfaces.${config.services.tailscale.interfaceName}.allowedTCPPorts =
        config.services.openssh.ports
        ++ [ paseoPort ];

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

      services.openssh = {
        enable = true;
        openFirewall = false;
        authorizedKeysInHomedir = false;
        settings = {
          PasswordAuthentication = false;
          KbdInteractiveAuthentication = false;
          PermitRootLogin = "no";
          AllowUsers = [ "marcos" ];
        };
        hostKeys = [
          {
            path = "/var/lib/ssh/ssh_host_ed25519_key";
            type = "ed25519";
          }
        ];
      };

      programs.zsh.enable = true;
      users.users.marcos = {
        isNormalUser = true;
        shell = pkgs.zsh;
        uid = agentUid;
        openssh.authorizedKeys.keys = [ (import ./_operator-key.nix) ];
      };
      home-manager = {
        users.marcos =
          {
            config,
            lib,
            osConfig,
            pkgs,
            ...
          }:
          {
            imports = [
              hm.cursor
              hm.pi
              hm.ponytail
              hm.base
            ];
            home.stateVersion = osConfig.system.stateVersion;
            home.file.".zed_server/${pkgs.zed-editor.remoteServerExecutableName}".source =
              lib.getExe' pkgs.zed-editor.remote_server pkgs.zed-editor.remoteServerExecutableName;
            xdg.configFile."zed/settings.json".source =
              let
                agent = package: args: {
                  type = "custom";
                  command = lib.getExe package;
                  inherit args;
                };
              in
              (pkgs.formats.json { }).generate "zed-settings.json" {
                agent_servers = {
                  "Claude Code" = agent pkgs.claude-agent-acp [ ];
                  Codex = agent pkgs.codex-acp [ ];
                  Pi = agent pkgs.pi-acp [ ];
                  Cursor = agent pkgs.cursor-cli [
                    "acp"
                    "--trust"
                  ];
                };
              };
            xdg.configFile."tea/config.yml".source =
              config.lib.file.mkOutOfStoreSymlink "/run/${teaLogin}/config.yml";
          };
      };
      systemd.services.${teaLogin} = {
        description = "Write tea's login for the forge from the agents token";
        wantedBy = [ "multi-user.target" ];
        unitConfig.RequiresMountsFor = guestSecrets;
        serviceConfig = {
          Type = "oneshot";
          RemainAfterExit = true;
          User = "marcos";
          RuntimeDirectory = teaLogin;
          RuntimeDirectoryMode = "0700";
          UMask = "0077";
        };
        path = [ pkgs.jaq ];
        enableStrictShellChecks = true;
        script = ''
          jaq -n --rawfile token ${guestSecrets}/forgejo-token --arg url https://${forge} \
            -f ${pkgs.writeText "tea-login.jq" ''{logins: [{name: "forge", url: $url, token: ($token | rtrimstr("\n")), default: true, user: "agents"}]}''} \
            > "$RUNTIME_DIRECTORY/config.yml"
        '';
      };

      nix = {
        channel.enable = false;
        settings = {
          experimental-features = [
            "nix-command"
            "flakes"
          ];
          max-jobs = 1;
          cores = 1;
          build-dir = "${config.microvm.writableStoreOverlay}/build";
        };
        nrBuildUsers = config.nix.settings.max-jobs;
      };
      systemd.tmpfiles.rules = [ "d ${config.nix.settings.build-dir} 0755 root root -" ];
      systemd.services.nix-daemon.serviceConfig = {
        OOMScoreAdjust = 500;
        MemoryHigh = "60%";
        MemoryMax = "65%";
        MemorySwapMax = 0;
        OOMPolicy = "continue";
      };
      environment.extraInit = forTokens (variable: value: ''export ${variable}="${value}"'');
      programs.git = {
        enable = true;
        config.credential = {
          "https://${forge}" = {
            username = "agents";
            helper = "!f() { test \"$1\" = get && echo \"password=$(cat ${guestSecrets}/forgejo-token)\"; }; f";
          };
        };
      };
      environment.systemPackages = [
        pkgs.tea
        pkgs.codex
        pkgs.ripgrep
        pkgs.jaq
        (pkgs.runCommand "jq" { } "mkdir -p $out/bin && ln -s ${lib.getExe pkgs.jaq} $out/bin/jq")
        pkgs.python3
      ];
      assertions =
        lib.mapAttrsToList (id: plugin: {
          assertion =
            plugin.source != "directory"
            || lib.any (context: context ? outputs) (lib.attrValues (builtins.getContext plugin.path))
            || builtins.pathExists "${plugin.path}/paseo-plugin.json";
          message = "Paseo plugin ${id} points at ${plugin.path}, which holds no paseo-plugin.json; its pin moved or dropped it";
        }) config.services.paseo.settings.plugins
        ++ [
          {
            assertion =
              lib.versions.majorMinor config.services.paseo.package.version
              == lib.versions.majorMinor (lib.importJSON ../.tack/pins.lock.json).paseo.version;
            message = "Paseo's module comes from the paseo pin (${(lib.importJSON ../.tack/pins.lock.json).paseo.version}) and its daemon from nixpkgs (${config.services.paseo.package.version}): move the frozen pin only to nixpkgs' minor release";
          }
        ];
      services.paseo = {
        enable = true;
        package = pkgs.paseo;
        user = "marcos";
        group = "users";
        relay.enable = false;
        listenAddress = "0.0.0.0";
        port = paseoPort;
        hostnames = [ "agents" ];
        settings = {
          version = 1;
          pluginsEnabled = true;
          plugins.host-monitor = {
            source = "directory";
            path = "${inputs.paseo-kit}/plugins/host-monitor";
            enabled = true;
          };
          plugins.pdf-panel = {
            source = "directory";
            path = "${inputs.paseo}/plugin-examples/pdf-panel";
            enabled = true;
          };
          plugins.better-paseo = {
            source = "directory";
            path = "${betterPaseo pkgs}";
            enabled = true;
          };
          features = {
            dictation.enabled = false;
            webUi.enabled = true;
          };
          daemon = {
            cors.allowedOrigins = [ ];
            relay.enabled = false;
            mcp.injectIntoAgents = true;
            usage.enabled = true;
            browserTools.enabled = false;
            enableTerminalAgentHooks = true;
            terminalProfiles = [
              {
                id = "claude";
                name = "Claude Code";
                command = "claude";
                args = [ "{{{prompt}}}" ];
                icon = "claude";
              }
              {
                id = "pi";
                name = "Pi";
                command = "pi";
                args = [ "{{{prompt}}}" ];
                icon = "pi";
              }
            ];
          };
          agents = {
            resumeOnStartup = false;
            providers = lib.mergeAttrsList [
              (lib.genAttrs [ "muse" "antigravity" "copilot" "opencode" ] (_: {
                enabled = false;
              }))
              {
                cursor = {
                  extends = "acp";
                  label = "Cursor";
                  command = [
                    "cursor-agent"
                    "acp"
                    "--trust"
                  ];
                };
              }
            ];
          };
        };
      };
      systemd.services.paseo = {
        wants = [
          "network-online.target"
          "${teaLogin}.service"
        ];
        after = [
          "network-online.target"
          "${teaLogin}.service"
        ];
        unitConfig.RequiresMountsFor = [
          "/home"
          guestSecrets
        ];
        serviceConfig = {
          RuntimeDirectory = "paseo";
          EnvironmentFile = "-/run/paseo/tokens.env";
          ExecStartPre = lib.getExe (
            pkgs.writeShellApplication {
              name = "paseo-tokens";
              text = ''
                umask 077
                password=$(cat ${guestSecrets}/paseo-password) || password=
                case $password in
                  "" | *"'"*)
                    echo "paseo-tokens: the Paseo password is missing, empty or holds a single quote; refusing to serve the tailnet without it" >&2
                    exit 1
                    ;;
                esac
                {
                  ${forTokens (variable: value: ''printf "%s='%s'\n" ${variable} "${value}"'')}
                } > "$RUNTIME_DIRECTORY/tokens.env"
              '';
            }
          );
        };
      };
    };
in
{
  options.fleet.paseoPort = lib.mkOption {
    type = lib.types.port;
    description = "Port on the agents guest where the Paseo daemon takes clients: it binds every interface and the guest's firewall admits the port on the tailnet interface alone; the `tofu` app hands it to `opentofu/tailscale` as `fleet.ports.paseo`.";
  };
  config.fleet.paseoPort = 6767;
  options.fleet.agentsGrafanaPort = lib.mkOption {
    type = lib.types.port;
    description = "Bastion port where the LAN proxy serves Grafana and nothing else, for the agents guest: the firewall admits it on the tailnet interface alone; the `tofu` app hands it to `opentofu/tailscale` as `fleet.ports.agents_grafana`.";
  };
  config.fleet.agentsGrafanaPort = 4443;
  config.flake.checks.${config.fleet.hosts.bastion.system}.better-paseo =
    betterPaseo config.flake.nixosConfigurations.bastion.pkgs;

  config.flake.modules.nixos.agents =
    {
      config,
      lib,
      pkgs,
      ...
    }:
    let
      inherit (config.microvm) stateDir;
      install = lib.getExe' pkgs.coreutils "install";
      tokens = lib.attrNames tokenVariables;
      secret = name: config.sops.secrets."agents-${name}".path;
      scope = lib.concatStringsSep " " (
        map (builtins.hashFile "sha256") [
          ./agents.nix
          ./rex.nix
          ./_agent-keys.nix
          ./_operator-key.nix
        ]
        ++ [ inputs.rex.narHash ]
      );
    in
    {
      imports = [ inputs.microvm.nixosModules.host ];

      nixpkgs.config.allowUnfreePackages = [
        "claude-code"
        "cursor-cli"
      ];
      microvm.host.installCommand = false;
      hardware.ksm.enable = false;
      security.wrappers.qemu-bridge-helper.enable = false;

      boot.kernel.sysctl."net.ipv4.conf.all.forwarding" = lib.mkDefault true;
      systemd.network.networks."20-agents" = {
        matchConfig.Name = tap;
        address = [ "${hostAddress}/24" ];
        networkConfig = {
          IPv6AcceptRA = false;
          LinkLocalAddressing = "no";
        };
        linkConfig.RequiredForOnline = "no";
      };
      networking.nftables.tables.agents = {
        family = "inet";
        content = ''
          set egress_tcp {
            type inet_service
            size 4096
            flags dynamic
            timeout 1d
          }
          set egress_udp {
            type inet_service
            size 4096
            flags dynamic
            timeout 1d
          }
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
            iifname "${tap}" ct state new tcp dport != { 53, 80, 443 } tcp dport != @egress_tcp add @egress_tcp { tcp dport } log prefix "agents-egress: "
            iifname "${tap}" ct state new udp dport != { 53, 123, 443, 3478, 41641 } udp dport != @egress_udp add @egress_udp { udp dport } log prefix "agents-egress: "
          }
          chain postrouting {
            type nat hook postrouting priority srcnat; policy accept;
            iifname "${tap}" masquerade
          }
        '';
      };
      systemd.services.forgejo-config = lib.mkIf config.services.forgejo.enable {
        serviceConfig.LoadCredential = [
          "claude-token:${secret "claude-token"}"
          "forgejo-token:${secret "forgejo-token"}"
        ];
        script = lib.mkAfter ''
          api -X PATCH "$base/admin/users/agents" \
            --data '{"login_name":"agents","source_id":0,"restricted":true,"admin":false,"max_repo_creation":0}' > /dev/null
          live=$(tr -d '\n' < "$CREDENTIALS_DIRECTORY/forgejo-token" | tail -c 8)
          [ ''${#live} -eq 8 ]
          tokens=$(api "$base/admin/users/agents/tokens?limit=50")
          keep=$(jaq -er --arg live "$live" -f ${pkgs.writeText "live-token.jq" "map(select(.token_last_eight == $live)) | first | .id"} <<< "$tokens")
          jaq -r --argjson keep "$keep" -f ${pkgs.writeText "older-tokens.jq" ".[] | select(.id < $keep) | .id"} <<< "$tokens" |
            while read -r id; do
              api -X DELETE "$base/admin/users/agents/tokens/$id" > /dev/null
            done
          jaq -n --rawfile value "$CREDENTIALS_DIRECTORY/claude-token" -f ${pkgs.writeText "actions-secret.jq" ''{data: ($value | rtrimstr("\n"))}''} |
            api -X PUT "$base/repos/marcos/infra/actions/secrets/CLAUDE_CODE_OAUTH_TOKEN" --data @- > /dev/null
          jaq -n --rawfile value "$CREDENTIALS_DIRECTORY/forgejo-token" -f ${pkgs.writeText "actions-secret.jq" ''{data: ($value | rtrimstr("\n"))}''} |
            api -X PUT "$base/repos/marcos/infra/actions/secrets/AGENTS_FORGEJO_TOKEN" --data @- > /dev/null
        '';
      };
      systemd.services.forgejo.preStart = lib.mkIf config.services.forgejo.enable (
        lib.mkAfter ''
          if ! ${lib.getExe config.services.forgejo.package} admin user list | while read -r _ user _; do [ "$user" != agents ] || echo found; done | grep -q found; then
            ${lib.getExe config.services.forgejo.package} admin user create --username agents --email agents@${domain} --random-password --restricted --must-change-password=false >/dev/null ||
              echo "forgejo: creating the agents user failed" >&2
          fi
        ''
      );

      users.users.marcos.uid = agentUid;

      microvm.vms.agents = {
        config = guest;
        restartIfChanged = false;
      };
      systemd.tmpfiles.settings.agents."/nix/var/nix/gcroots/agents-booted"."L+".argument =
        "${stateDir}/agents/booted";

      services.caddy.virtualHosts."*.${domain}:${toString grafanaPort}" = {
        logFormat = null;
        extraConfig = ''
          import porkbun
          import identity
          import headers
          @grafana host ${grafana}
          handle @grafana {
            import session
            reverse_proxy ${config.fleet.web.apps.grafana.address}:${toString config.fleet.web.apps.grafana.port}
          }
          handle {
            abort
          }
        '';
      };
      networking.firewall.interfaces.${config.services.tailscale.interfaceName}.allowedTCPPorts = [
        grafanaPort
      ];

      sops.secrets = lib.mkMerge [
        {
          agents-tailscale-auth-key.key = "agents/tailscale-auth-key";
          agents-claude-token.restartUnits = [ "forgejo-config.timer" ];
          agents-forgejo-token.restartUnits = [ "forgejo-config.timer" ];
        }
        (lib.listToAttrs (
          map (
            name:
            lib.nameValuePair "agents-${name}" (
              lib.mkMerge [
                {
                  key = "agents/${name}";
                  restartUnits = [ "agents-restart.service" ];
                }
                (lib.mkIf (sharedKeys ? ${name}) { sopsFile = ../secrets/shared/agents.yaml; })
              ]
            )
          ) tokens
        ))
      ];

      systemd.services = {
        agents-restart = {
          description = "Restart the agent MicroVM when its definition or a token changes";
          wantedBy = [ "multi-user.target" ];
          restartTriggers = [ scope ];
          serviceConfig = {
            Type = "oneshot";
            RemainAfterExit = true;
            UMask = "0077";
          };
          enableStrictShellChecks = true;
          script = ''
            want="${scope} $(cat ${lib.concatMapStringsSep " " secret tokens} | sha256sum)"
            seen=/run/agents-restart
            if [ -e "$seen" ] && [ "$(cat "$seen")" != "$want" ]; then
              systemctl try-restart --no-block microvm@agents.service
            fi
            printf '%s\n' "$want" > "$seen"
          '';
        };
        "microvm-virtiofsd@agents".serviceConfig = {
          RuntimeDirectory = baseNameOf hostSecrets;
          ExecStartPre = [
            "${install} -m 0400 ${secret "tailscale-auth-key"} ${hostSecrets}/tailscale-auth-key"
          ]
          ++ map (
            name: "${install} -o ${toString agentUid} -m 0400 ${secret name} ${hostSecrets}/${name}"
          ) tokens;
        };
        agents-state = {
          description = "Create the agents MicroVM's state directory on its dataset";
          requiredBy = [ "install-microvm-agents.service" ];
          before = [ "install-microvm-agents.service" ];
          unitConfig.RequiresMountsFor = stateDir;
          restartIfChanged = false;
          serviceConfig = {
            Type = "oneshot";
            RemainAfterExit = true;
            ExecStart = "${lib.getExe' config.systemd.package "systemd-tmpfiles"} --create --prefix=${stateDir}/agents";
          };
        };
        "microvm@agents" = {
          requires = [
            "install-microvm-agents.service"
            "nftables.service"
          ];
          after = [ "nftables.service" ];
          serviceConfig = {
            CPUWeight = 50;
            UMask = "0077";
            ExecStartPre = "${lib.getExe' pkgs.coreutils "rm"} -f ${storeImage}";
          };
        };
      };
    };
}
