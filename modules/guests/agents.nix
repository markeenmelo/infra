{
  config,
  inputs,
  lib,
  ...
}:
let
  paseoPort = 6767;
  paseoHost = "agents.stegosaurus-tiaki.ts.net";
  bastion = config.fleet.hosts.bastion.tailnetAddress;
  inherit (config.fleet) domain;
  forge = "git.${domain}";
  tailnetAddresses = [
    "100.77.30.95"
    "fd7a:115c:a1e0::862c:1e60"
  ];
  reaches = [
    "grafana"
    "git"
    "search"
  ];
  inherit (config.flake.modules.nixos)
    claude-agent
    git
    home-manager
    minimal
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
  betterPaseo = pkgs: pkgs.callPackage ../../pkgs/better-paseo.nix { src = inputs.better-paseo; };
  tokenVariables = lib.mergeAttrsList [
    sharedKeys
    {
      github-token = [
        sharedKeys.github-token
        "GITHUB_TOKEN"
      ];
      paseo-password = "PASEO_PASSWORD";
      grafana-token = "GRAFANA_SERVICE_ACCOUNT_TOKEN";
      forgejo-token = [ ];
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
        variables: line:
        lib.concatStrings (
          lib.mapAttrsToList (file: variable: ''
            if [ -r ${guestSecrets}/${file} ]; then
              ${lib.concatMapStringsSep "\n" (name: line name "$(cat ${guestSecrets}/${file})") (
                lib.toList variable
              )}
            fi
          '') (lib.filterAttrs (_: variable: variable != [ ]) variables)
        );
    in
    {
      imports = [
        home-manager
        "${inputs.paseo}/nix/module.nix"
        claude-agent
        git
        minimal
        rex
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
      microvm = {
        mem = 8192;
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
      fileSystems."/home".neededForBoot = true;
      systemd.network.networks."10-uplink".matchConfig.MACAddress = mac;
      networking.firewall.enable = true;
      networking.hosts.${bastion} = map (app: "${app}.${domain}") reaches;
      services.openssh.settings.AllowUsers = [ "marcos" ];

      programs.zsh.enable = true;
      users.users.marcos = {
        isNormalUser = true;
        shell = pkgs.zsh;
        uid = agentUid;
        openssh.authorizedKeys.keys = [ (import ../operating/_operator-key.nix) ];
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
              hm.ponytail
              hm.base
              hm.tools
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
                  "Claude Code" =
                    agent inputs.llm-agents.packages.${pkgs.stdenv.hostPlatform.system}.claude-agent-acp
                      [ ];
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
      environment.extraInit = forTokens (removeAttrs tokenVariables [ "paseo-password" ]) (
        variable: value: ''export ${variable}="${value}"''
      );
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
        pkgs.ripgrep
        pkgs.jaq
        pkgs.jq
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
              == lib.versions.majorMinor (lib.importJSON ../../.tack/pins.lock.json).paseo.version;
            message = "Paseo's module comes from the paseo pin (${(lib.importJSON ../../.tack/pins.lock.json).paseo.version}) and its daemon from llm-agents (${config.services.paseo.package.version}): move the frozen pin only to llm-agents' minor release";
          }
        ];
      services.paseo = {
        enable = true;
        package = inputs.llm-agents.packages.${pkgs.stdenv.hostPlatform.system}.paseo;
        user = "marcos";
        group = "users";
        relay.enable = false;
        listenAddress = "127.0.0.1";
        port = paseoPort;
        hostnames = [ paseoHost ];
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
            ];
          };
          agents = {
            resumeOnStartup = false;
            providers = lib.genAttrs [ "codex" "pi" "muse" "antigravity" "copilot" "opencode" ] (_: {
              enabled = false;
            });
          };
        };
      };
      systemd.services.paseo-tailscale-serve =
        let
          tailscale = lib.getExe config.services.tailscale.package;
          serve = "${tailscale} serve --https=${toString paseoPort}";
        in
        {
          description = "Serve Paseo over HTTPS on the tailnet";
          wantedBy = [ "multi-user.target" ];
          requires = [ "tailscaled.service" ];
          after = [ "tailscaled.service" ];
          serviceConfig = {
            Type = "oneshot";
            RemainAfterExit = true;
            Restart = "on-failure";
            RestartSec = 5;
            ExecStartPre = "${tailscale} wait";
            ExecStart = "${serve} --bg http://127.0.0.1:${toString paseoPort}";
            ExecStop = "${serve} off";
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
                  ${forTokens tokenVariables (variable: value: ''printf "%s='%s'\n" ${variable} "${value}"'')}
                } > "$RUNTIME_DIRECTORY/tokens.env"
              '';
            }
          );
        };
      };
    };
in
{
  options.fleet.paseoUrl = lib.mkOption {
    type = lib.types.str;
    description = "Paseo's address on the tailnet, which the start page links and the browsers pin.";
  };
  config.fleet.paseoUrl = "https://${paseoHost}:${toString paseoPort}";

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
          ./_microvm-guest.nix
          ./_microvm-host.nix
          ./_tailnet-resolvers.nix
          ../desktop/rex.nix
          ../nix/minimal.nix
          ./claude.nix
          ./_claude-privacy.nix
          ./_mcp.nix
          ./ponytail.nix
          ./_agent-keys.nix
          ../operating/_operator-key.nix
        ]
        ++ [ inputs.rex.narHash ]
      );
    in
    {
      imports = [
        (import ./_microvm-host.nix {
          inherit inputs tap hostAddress;
          name = "agents";
          sets = ''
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
          '';
          forward = [
            ''iifname "${tap}" ct state new tcp dport != { 53, 80, 443 } tcp dport != @egress_tcp add @egress_tcp { tcp dport } log prefix "agents-egress: "''
            ''iifname "${tap}" ct state new udp dport != { 53, 123, 443, 3478, 41641 } udp dport != @egress_udp add @egress_udp { udp dport } log prefix "agents-egress: "''
          ];
        })
      ];

      hardware.ksm.enable = false;
      security.wrappers.qemu-bridge-helper.enable = false;
      systemd.services.forgejo-config = lib.mkIf config.services.forgejo.enable {
        serviceConfig.LoadCredential = [
          "claude-token:${secret "claude-token"}"
          "forgejo-token:${secret "forgejo-token"}"
          "github-token:${secret "github-token"}"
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
          jaq -n --rawfile value "$CREDENTIALS_DIRECTORY/github-token" -f ${pkgs.writeText "actions-secret.jq" ''{data: ($value | rtrimstr("\n"))}''} |
            api -X PUT "$base/repos/marcos/infra/actions/secrets/UPDATE_GITHUB_TOKEN" --data @- > /dev/null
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

      fleet.web.clients.agents-guest = {
        addresses = tailnetAddresses;
        apps = reaches;
      };

      sops.secrets = lib.mkMerge [
        {
          agents-tailscale-auth-key.key = "agents/tailscale-auth-key";
          agents-claude-token = {
            key = "agents/claude-token";
            sopsFile = ../../secrets/shared/agents.yaml;
            restartUnits = [ "forgejo-config.timer" ];
          };
          agents-forgejo-token.restartUnits = [ "forgejo-config.timer" ];
          agents-github-token.restartUnits = [ "forgejo-config.timer" ];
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
                (lib.mkIf (sharedKeys ? ${name}) { sopsFile = ../../secrets/shared/agents.yaml; })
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
        "microvm@agents".serviceConfig.ExecStartPre = "${lib.getExe' pkgs.coreutils "rm"} -f ${storeImage}";
      };
    };
}
