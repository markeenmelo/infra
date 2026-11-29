{ config, lib, ... }:
let
  wired = lib.filterAttrs (_: host: host.lan != null) config.fleet.hosts;
  lan = lib.mapAttrs (_: host: removeAttrs host.lan [ "routes" ]) wired;
  routes = lib.mergeAttrsList (lib.mapAttrsToList (_: host: host.lan.routes) wired);
  edge = config.fleet.hosts.edge.publicAddress;
  gateways = lib.unique (lib.mapAttrsToList (_: host: host.gateway) lan);
  gateway =
    assert lib.assertMsg (
      lib.length gateways == 1
    ) "every fleet.hosts.*.lan must name the one UniFi gateway, found: ${toString gateways}";
    lib.head gateways;
  hosts = builtins.toJSON (lib.mapAttrs (_: host: host.tailnetAddress) config.fleet.hosts);
  telemetry = builtins.toJSON (lib.mapAttrs (_: host: host.telemetry) config.fleet.hosts);
  settings = ../opentofu/unifi/settings.json;
  program = ../opentofu/unifi/settings.jq;
  filterRules = ../opentofu/unifi/content-filter.json;
  filterProgram = ../opentofu/unifi/content-filter.jq;
  inherit (config.flake.modules.nixos) postgresql;
  statePort = config.flake.nixosConfigurations.bastion.config.services.postgresql.settings.port;
  oracle = config.flake.nixosConfigurations.edge.config;
  tailscalePort = oracle.services.tailscale.port;
  unlockPorts = lib.unique (
    lib.mapAttrsToList (_: host: host.unlock.port) (
      lib.filterAttrs (_: host: host.unlock != null) config.fleet.hosts
    )
  );
  deployKeys =
    let
      keys = map (lib.removePrefix "restrict ") oracle.users.users.deploy.openssh.authorizedKeys.keys;
    in
    assert lib.assertMsg (lib.all (lib.hasPrefix "ssh-") keys)
      "a deploy key carries options beyond `restrict`, which the stock image would apply to the install login: ${toString keys}";
    lib.concatStringsSep "\n" keys;
  operatorNames = config.fleet.operators;
  operators = map (name: config.fleet.hosts.${name}.tailnetAddress) operatorNames;
in
{
  fleet.operators = [
    "thinkpad"
    "beast"
  ];

  flake.modules.nixos.opentofu-state =
    { config, lib, ... }:
    {
      imports = [ postgresql ];
      services.postgresql = {
        enableTCPIP = true;
        ensureDatabases = [ "tofu" ];
        ensureUsers = [
          {
            name = "tofu";
            ensureDBOwnership = true;
          }
        ];
        # shortcut: trusts the operator machines' tailnet addresses, so any process on one, the games beast runs as marcos included, can rewrite or delete the encrypted state, move to scram with a sops password once a machine has other users or runs code the operator no longer trusts
        authentication = lib.concatMapStrings (address: "host tofu tofu ${address}/32 trust\n") operators;
      };
      networking.firewall.extraInputRules = ''
        iifname "${config.services.tailscale.interfaceName}" ip saddr { ${lib.concatStringsSep ", " operators} } tcp dport ${toString config.services.postgresql.settings.port} accept
      '';
    };

  perSystem =
    { lib, pkgs, ... }:
    {
      apps.tofu = {
        meta.description = "tofu PROJECT ARGS: run OpenTofu in opentofu/PROJECT with the operator credentials and the project's host-shared api.yaml when it has one, state in schema PROJECT of bastion's tofu database";
        program = pkgs.writeShellApplication {
          name = "tofu";
          runtimeInputs = [
            pkgs.git
            pkgs.opentofu
            pkgs.sops
          ];
          text = ''
            project=$1
            shift
            for arg in "$@"; do
              if [[ $arg =~ ^--?(force-copy|reconfigure)(=.*)?$|^--?lock= ]]; then
                echo "tofu: $arg is not allowed" >&2
                exit 1
              fi
            done
            cd "$(git rev-parse --show-toplevel)"
            export PG_CONN_STR=${lib.escapeShellArg "postgres://tofu@${config.fleet.hosts.bastion.tailnetAddress}:${toString statePort}/tofu?sslmode=disable"}
            export PG_SCHEMA_NAME=$project
            export TF_VAR_fleet_domain=${lib.escapeShellArg config.fleet.domain}
            export TF_VAR_fleet_hosts=${lib.escapeShellArg hosts}
            export TF_VAR_fleet_telemetry=${lib.escapeShellArg telemetry}
            export TF_VAR_fleet_lan=${lib.escapeShellArg (builtins.toJSON lan)}
            export TF_VAR_fleet_routes=${lib.escapeShellArg (builtins.toJSON routes)}
            export TF_VAR_fleet_game_cache=${
              lib.escapeShellArg (
                builtins.toJSON {
                  address = config.fleet.hosts.bastion.lan.gameCache;
                  names = import ./_game-cache-names.nix;
                }
              )
            }
            export TF_VAR_fleet_edge_address=${lib.escapeShellArg edge}
            export TF_VAR_fleet_cache_port=${toString config.fleet.cachePort}
            export TF_VAR_fleet_nix_cache_port=${toString config.fleet.nixCachePort}
            export TF_VAR_fleet_circus=${
              lib.escapeShellArg (
                builtins.toJSON {
                  port = config.fleet.circusPort;
                  rpc_port = config.fleet.circusRpcPort;
                  garage_port = config.fleet.garagePort;
                  agents = lib.attrNames (removeAttrs config.fleet.circusAgents [ "bastion" ]);
                }
              )
            }
            export TF_VAR_fleet_public_port=${toString config.fleet.publicPort}
            export TF_VAR_fleet_bans_port=${toString config.fleet.bansPort}
            export TF_VAR_fleet_paseo_port=${toString config.fleet.paseoPort}
            export TF_VAR_fleet_operators=${lib.escapeShellArg (builtins.toJSON operatorNames)}
            export TF_VAR_fleet_state_port=${toString statePort}
            export TF_VAR_fleet_tailscale_port=${toString tailscalePort}
            export TF_VAR_fleet_unlock_ports=${lib.escapeShellArg (builtins.toJSON unlockPorts)}
            export TF_VAR_fleet_deploy_keys=${lib.escapeShellArg deployKeys}
            export TF_CLI_ARGS_init="-input=false -lockfile=readonly"
            command=$(printf '%q ' tofu -chdir="opentofu/$project" "$@")
            if [ -e "secrets/$project/api.yaml" ]; then
              command="sops exec-env $(printf '%q %q' "secrets/$project/api.yaml" "$command")"
            fi
            exec sops exec-env "secrets/$project/operator.yaml" "$command"
          '';
        };
      };
      apps.unifi-settings = {
        meta.description = "unifi-settings check|apply: compare the gateway settings no provider writes with opentofu/unifi/settings.json, or merge them in, and check the content filter against opentofu/unifi/content-filter.json";
        program = pkgs.writeShellApplication {
          name = "unifi-settings";
          runtimeInputs = [
            pkgs.curl
            pkgs.git
            pkgs.jaq
            pkgs.sops
          ];
          text = ''
            case ''${1-} in
              check | apply) ;;
              *)
                echo "usage: unifi-settings check|apply" >&2
                exit 2
                ;;
            esac
            if [ -z "''${UNIFI_SETTINGS_DECRYPTED-}" ]; then
              cd "$(git rev-parse --show-toplevel)"
              export UNIFI_SETTINGS_DECRYPTED=1
              exec sops exec-env secrets/unifi/operator.yaml "$(printf '%q ' "$0" "$@")"
            fi
            if [ -z "''${UNIFI_API_KEY-}" ]; then
              echo "secrets/unifi/operator.yaml has no UNIFI_API_KEY" >&2
              exit 1
            fi
            # shortcut: unverified TLS like the provider's allow_insecure, verify once the gateway serves a certificate for the domain
            api() {
              curl -fsSk --max-time 30 -H @<(printf 'X-API-KEY: %s\n' "$UNIFI_API_KEY") \
                -H 'Content-Type: application/json' "$@"
            }
            drift() {
              api https://${gateway}/proxy/network/api/s/default/get/setting |
                jaq --slurpfile want ${settings} -f ${program}
            }
            rules=$(api https://${gateway}/proxy/network/v2/api/site/default/content-filtering)
            networks=$(api https://${gateway}/proxy/network/api/s/default/rest/networkconf)
            filters=$(jaq -n --argjson rules "$rules" --argjson networks "$networks" --slurpfile want ${filterRules} \
              -f ${filterProgram})
            changes=$(drift)
            jaq -r '.[] | "setting \(.key):", "  \(.changes[])"' <<< "$changes"
            jaq -r '.[]' <<< "$filters"
            if [ "$1" = check ]; then
              jaq -e 'length == 0' <<< "$changes" > /dev/null && jaq -e 'length == 0' <<< "$filters" > /dev/null
              exit
            fi
            jaq -c '.[]' <<< "$changes" | while read -r change; do
              jaq .body <<< "$change" |
                api -X PUT --data-binary @- "https://${gateway}/proxy/network/api/s/default/set/setting/$(jaq -r .key <<< "$change")" |
                jaq -e '(.meta.rc // "ok") == "ok"' > /dev/null
            done
            if ! drift | jaq -e 'length == 0' > /dev/null; then
              echo "still drifting after apply" >&2
              exit 1
            fi
            if jaq -e 'length > 0' <<< "$filters" > /dev/null; then
              echo "the content filter is only checked: change it in the Network UI" >&2
              exit 1
            fi
          '';
        };
      };
      checks.unifi-settings = pkgs.runCommand "unifi-settings" { nativeBuildInputs = [ pkgs.jaq ]; } ''
        jaq -n '{meta: {rc: "ok"}, data: [{key: "usg", upnp_enabled: true, kept: 1}, {key: "doh", state: "manual"}]}' > have.json
        jaq -n '{usg: {upnp_enabled: false}, doh: {state: "manual"}, usg_geo: {ip_filtering: {enabled: true}}}' > want.json
        jaq --slurpfile want want.json -f ${program} have.json | jaq -e '
          map(.key) == ["usg", "usg_geo"]
          and .[0].changes == ["upnp_enabled: true -> false"]
          and .[0].body == {key: "usg", upnp_enabled: false, kept: 1}
          and .[1].body == {key: "usg_geo", ip_filtering: {enabled: true}}'
        networks='{"meta": {"rc": "ok"}, "data": [{"_id": "h", "name": "Home"}, {"_id": "k", "name": "Kids"}]}'
        rule='{"name": "AdBlock", "enabled": true, "categories": ["FAMILY", "ADVERTISEMENT"], "safe_search": [], "network_ids": ["k", "h"], "client_macs": [], "allow_list": [], "block_list": [], "schedule": {"mode": "ALWAYS"}}'
        jaq -n '[{name: "AdBlock", enabled: true, categories: ["ADVERTISEMENT", "FAMILY"], safe_search: [], networks: ["Home", "Kids"], client_macs: [], allow_list: [], block_list: [], schedule: {mode: "ALWAYS"}}]' > rules.json
        jaq -n --argjson rules "[$rule]" --argjson networks "$networks" --slurpfile want rules.json -f ${filterProgram} | jaq -e '. == []'
        jaq -n --argjson rules "$(jaq -c '[.network_ids = ["k"]]' <<< "$rule")" --argjson networks "$networks" --slurpfile want rules.json -f ${filterProgram} |
          jaq -e 'length == 2 and (.[0] | startswith("content filter AdBlock: want")) and (.[1] | test("\"networks\":\\[\"Kids\"\\]"))'
        jaq -n --argjson rules '[]' --argjson networks "$networks" --slurpfile want ${filterRules} -f ${filterProgram} > /dev/null
        jaq --slurpfile want ${settings} -f ${program} have.json > /dev/null
        touch $out
      '';
    };
}
