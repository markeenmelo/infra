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
  inherit (config.flake.modules.nixos) claude-agent git;
  inherit (config.flake.modules.homeManager) agent-tools;
  tap = "vm-agents";
  hostAddress = "10.201.0.1";
  guestAddress = "10.201.0.2";
  mac = "02:00:00:00:00:01";
  hostSecrets = "/run/agents-secrets";
  guestSecrets = "/run/host-secrets";
  storeImage = "store.img";
  agentUid = 1000;
  sharedKeys = import ./_agent-keys.nix;
  tokenVariables = sharedKeys // {
    paseo-password = "PASEO_PASSWORD";
    grafana-token = "GRAFANA_SERVICE_ACCOUNT_TOKEN";
    forgejo-token = "FORGEJO_TOKEN";
  };

  guest =
    {
      config,
      lib,
      pkgs,
      ...
    }:
    let
      tea = pkgs.writeShellScriptBin "tea" ''
        GITEA_INSTANCE_URL=https://${forge} GITEA_TOKEN=$(cat ${guestSecrets}/forgejo-token) exec ${lib.getExe pkgs.tea} "$@"
      '';
      forTokens =
        line:
        lib.concatStrings (
          lib.mapAttrsToList (file: variable: ''
            if [ -r ${guestSecrets}/${file} ]; then
              ${line variable "$(cat ${guestSecrets}/${file})"}
            fi
          '') tokenVariables
        );
    in
    {
      imports = [
        inputs.home-manager.nixosModules.home-manager
        inputs.paseo.nixosModules.paseo
        claude-agent
        git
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
        vcpu = 4;
        mem = 12288;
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
      # shortcut: the guest reaches the forge on bastion's 443, move it to the agents port once agentsGrafanaPort is renamed to serve both
      networking.hosts.${bastion} = [
        grafana
        forge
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

      users.users.marcos = {
        isNormalUser = true;
        uid = agentUid;
        openssh.authorizedKeys.keys = [ (import ./_operator-key.nix) ];
      };
      home-manager = {
        # shortcut: Home Manager master trails nixpkgs unstable after a branch-off and warns on every evaluation; drop once their versions match again
        sharedModules = [ { home.enableNixpkgsReleaseCheck = false; } ];
        useGlobalPkgs = true;
        useUserPackages = true;
        users.marcos = {
          imports = [ agent-tools ];
          home.stateVersion = config.system.stateVersion;
        };
      };

      nix = {
        channel.enable = false;
        settings = {
          experimental-features = [
            "nix-command"
            "flakes"
          ];
          max-jobs = 1;
          cores = 2;
          build-dir = "${config.microvm.writableStoreOverlay}/build";
        };
      };
      systemd.tmpfiles.rules = [ "d ${config.nix.settings.build-dir} 0755 root root -" ];
      systemd.services.nix-daemon.serviceConfig.OOMScoreAdjust = 500;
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
        tea
        pkgs.ripgrep
        inputs.llm-agents.packages.${pkgs.stdenv.hostPlatform.system}.cursor-agent
      ];
      assertions =
        let
          llm = inputs.llm-agents.packages.${pkgs.stdenv.hostPlatform.system};
          module = inputs.paseo.packages.${pkgs.stdenv.hostPlatform.system}.default.version;
        in
        [
          {
            assertion = llm.paseo.version == module && llm.paseo-desktop.version == module;
            message = "llm-agents has Paseo ${llm.paseo.version} and its desktop app ${llm.paseo-desktop.version}, but the paseo pin, whose NixOS module runs them, is at ${module}; move both to one release";
          }
        ];
      services.paseo = {
        enable = true;
        package = inputs.llm-agents.packages.${pkgs.stdenv.hostPlatform.system}.paseo;
        user = "marcos";
        group = "users";
        relay.enable = false;
        listenAddress = "0.0.0.0";
        port = paseoPort;
        hostnames = [ "agents" ];
        settings = {
          version = 1;
          pluginsEnabled = true;
          plugins =
            lib.mapAttrs
              (_: path: {
                source = "directory";
                inherit path;
                enabled = true;
              })
              {
                follow-up = "${inputs.paseo-follow-up}";
                host-monitor = "${inputs.paseo-kit}/plugins/host-monitor";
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
            providers =
              lib.genAttrs [ "muse" "antigravity" "copilot" "opencode" "codex" ] (_: {
                enabled = false;
              })
              // {
                cursor = {
                  extends = "acp";
                  label = "Cursor";
                  description = "Cursor's coding agent";
                  command = [
                    "cursor-agent"
                    "acp"
                  ];
                };
              };
          };
        };
      };
      # shortcut: /home/agent stays a symlink so the absolute paths in Paseo's and the Nix profile's state still resolve; drop it with this unit once nothing under /home/marcos names /home/agent
      systemd.services.home-move = {
        description = "Move the operator's home from /home/agent to /home/marcos, finishing an interrupted move";
        wantedBy = [ "sysinit.target" ];
        requiredBy = [
          "home-manager-marcos.service"
          "paseo.service"
        ];
        before = [
          "systemd-tmpfiles-setup.service"
          "sysinit.target"
          "sshd.service"
          "paseo.service"
          "home-manager-marcos.service"
        ];
        after = [ "local-fs.target" ];
        unitConfig = {
          DefaultDependencies = false;
          RequiresMountsFor = "/home";
        };
        serviceConfig = {
          Type = "oneshot";
          RemainAfterExit = true;
        };
        enableStrictShellChecks = true;
        script = ''
          projects=/home/marcos/.claude/projects
          if [ -d /home/agent ] && [ ! -L /home/agent ]; then
            if [ -e /home/marcos ]; then
              rmdir /home/marcos
            fi
            mv /home/agent /home/marcos
          fi
          if [ ! -e /home/agent ] && [ ! -L /home/agent ]; then
            ln -s marcos /home/agent
          fi
          for project in "$projects/-home-agent" "$projects"/-home-agent-*; do
            [ -e "$project" ] || continue
            target="$projects/-home-marcos''${project#"$projects"/-home-agent}"
            if [ -e "$target" ]; then echo "home-move: $target exists, leaving $project" >&2; else mv -- "$project" "$target"; fi
          done
          if [ -f /home/marcos/.claude.json ]; then
            sed -i -E 's#/home/agent([/"])#/home/marcos\1#g' /home/marcos/.claude.json
          fi
        '';
      };
      systemd.services.paseo = {
        wants = [ "network-online.target" ];
        after = [ "network-online.target" ];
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
          ./_agent-keys.nix
          ./_operator-key.nix
        ]
      );
    in
    {
      imports = [ inputs.microvm.nixosModules.host ];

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
            iifname "${tap}" ip daddr { 0.0.0.0/8, 10.0.0.0/8, 100.64.0.0/10, 127.0.0.0/8, 169.254.0.0/16, 172.16.0.0/12, 192.168.0.0/16, 224.0.0.0/3 } drop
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
              {
                key = "agents/${name}";
                restartUnits = [ "agents-restart.service" ];
              }
              // lib.optionalAttrs (sharedKeys ? ${name}) { sopsFile = ../secrets/shared/agents.yaml; }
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
        "microvm-virtiofsd@agents".serviceConfig.ExecStartPre = [
          "${install} -m 0400 ${secret "tailscale-auth-key"} ${hostSecrets}/tailscale-auth-key"
        ]
        ++ map (
          name: "${install} -o ${toString agentUid} -m 0400 ${secret name} ${hostSecrets}/${name}"
        ) tokens;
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
            UMask = "0077";
            ExecStartPre = "${lib.getExe' pkgs.coreutils "rm"} -f ${storeImage}";
          };
        };
      };
    };
}
