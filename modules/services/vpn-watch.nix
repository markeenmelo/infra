{ inputs, ... }:
{
  flake.modules.nixos.vpn-watch = {
    key = "fleet-vpn-watch";
    imports = [
      inputs.nixflix.inputs.vpn-confinement.nixosModules.default
      (
        {
          config,
          lib,
          pkgs,
          ...
        }:
        let
          confined =
            namespace:
            lib.attrNames (
              lib.filterAttrs (
                _: unit:
                unit.enable
                && unit.vpnConfinement.enable
                && unit.vpnConfinement.vpnNamespace == namespace
                && lib.elem "multi-user.target" unit.wantedBy
                && (unit.serviceConfig.Type or "simple") != "oneshot"
              ) config.systemd.services
            );
          piaNamespaces = lib.attrNames (
            lib.filterAttrs (_: namespace: namespace.enable && namespace.piaRegion != null) config.vpnNamespaces
          );
          perNamespace =
            f:
            lib.mkMerge (
              map f (lib.attrNames (lib.filterAttrs (_: namespace: namespace.enable) config.vpnNamespaces))
            );
          pia =
            namespace: region:
            pkgs.writeShellApplication {
              name = "${namespace}-pia";
              excludeShellChecks = [ "SC2016" ];
              runtimeInputs = [
                pkgs.curl
                pkgs.jaq
                pkgs.wireguard-tools
              ];
              text = ''
                umask 077
                cd "$RUNTIME_DIRECTORY"
                get() { curl -fsS --retry 3 --max-time 30 "$@"; }
                list=$(get https://serverlist.piaservers.net/vpninfo/servers/v6)
                server=$(head -n1 <<< "$list" |
                  jaq -ce --arg region ${region} --argjson pick "$RANDOM" '.regions[] | select(.id == $region) | .servers.wg | .[$pick % length]')
                cn=$(jaq -r .cn <<< "$server")
                get --form "username=<$CREDENTIALS_DIRECTORY/username" --form "password=<$CREDENTIALS_DIRECTORY/password" \
                  https://www.privateinternetaccess.com/api/client/v2/token | jaq -je .token > token
                wg genkey > key
                reply=$(get -G --connect-to "$cn::$(jaq -r .ip <<< "$server"):" --cacert ${../../assets/pia.crt} \
                  --data-urlencode pt@token --data-urlencode "pubkey=$(wg pubkey < key)" "https://$cn:1337/addKey")
                jaq -e '.status == "OK"' <<< "$reply" > /dev/null
                jaq -r --rawfile key key '[
                  "[Interface]",
                  "PrivateKey = \($key | rtrimstr("\n"))",
                  "Address = \(.peer_ip)",
                  "DNS = \(.dns_servers[0])",
                  "[Peer]",
                  "PublicKey = \(.server_key)",
                  "Endpoint = \(.server_ip):\(.server_port)",
                  "AllowedIPs = 0.0.0.0/0",
                  "PersistentKeepalive = 25"
                ] | join("\n")' <<< "$reply" > wg.conf
              '';
            };
        in
        {
          options = {
            systemd.services = lib.mkOption {
              type = lib.types.attrsOf (
                lib.types.submodule (
                  { config, ... }:
                  {
                    # shortcut: VPN-Confinement hides /run/nscd and /run/resolvconf without systemd's "-", so a confined unit starts after nscd creates the first, which nscd keeps by restarting in place (below); a confined unit started without /run/resolvconf still fails at namespace setup; drop both when upstream tolerates a missing path without exposing it once created
                    config.after = lib.mkIf config.vpnConfinement.enable [ "nscd.service" ];
                  }
                )
              );
            };
            vpnNamespaces = lib.mkOption {
              type = lib.types.attrsOf (
                lib.types.submodule (
                  { config, name, ... }:
                  {
                    options.piaRegion = lib.mkOption {
                      type = lib.types.nullOr lib.types.str;
                      default = null;
                      description = "Private Internet Access region id from its server list; each start of the tunnel registers a new key with one of the region's WireGuard servers and writes the config.";
                    };
                    config.wireguardConfigFile = lib.mkIf (config.piaRegion != null) "/run/pia-${name}/wg.conf";
                  }
                )
              );
            };
          };

          config = {
            fleet.alerts."VPN tunnel flapping" = {
              datasource = "loki";
              expr = "sum by (unit) (count_over_time({host=\"${config.networking.hostName}\", unit=~`.+-watch\\.service`} |= `restarting` [1h]))";
              threshold = 2;
              for = "0s";
              summary = "{{ $labels.unit }} has restarted its PIA tunnel three or more times in the last hour, so its handshake keeps going stale and the apps behind it are offline; `journalctl -u {{ $labels.unit }}` shows each stale handshake";
            };
            sops.secrets = lib.mkIf (piaNamespaces != [ ]) (
              lib.genAttrs [ "pia-username" "pia-password" ] (name: {
                key = "pia/${lib.removePrefix "pia-" name}";
                restartUnits = map (namespace: "${namespace}.service") piaNamespaces;
              })
            );
            systemd.services = lib.mkMerge [
              {
                nscd = {
                  stopIfChanged = false;
                  serviceConfig.RuntimeDirectoryPreserve = "restart";
                };
              }
              (perNamespace (
                namespace:
                let
                  inherit (config.vpnNamespaces.${namespace}) piaRegion;
                in
                {
                  ${namespace} = {
                    wants = map (name: "${name}.service") (confined namespace);
                    startLimitIntervalSec = 3600;
                    startLimitBurst = 120;
                    serviceConfig = lib.mkMerge [
                      {
                        Restart = "on-failure";
                        RestartSec = 30;
                      }
                      (lib.mkIf (piaRegion != null) {
                        ExecStartPre = lib.getExe (pia namespace piaRegion);
                        RestartSteps = 6;
                        RestartMaxDelaySec = "30min";
                        RuntimeDirectory = "pia-${namespace}";
                        RuntimeDirectoryMode = "0700";
                        LoadCredential = map (field: "${field}:${config.sops.secrets."pia-${field}".path}") [
                          "username"
                          "password"
                        ];
                      })
                    ];
                  };
                  "${namespace}-watch" = {
                    description = "Restart the ${namespace} tunnel when its handshake is stale";
                    path = [
                      pkgs.iproute2
                      pkgs.iputils
                      pkgs.wireguard-tools
                    ];
                    enableStrictShellChecks = true;
                    serviceConfig.Type = "oneshot";
                    script = ''
                      [ -e /run/netns/${namespace} ] || exit 0
                      since=$(systemctl show -P ActiveEnterTimestampMonotonic ${namespace}.service)
                      (( $(cut -d. -f1 /proc/uptime) - since / 1000000 < 300 )) && exit 0
                      stale() {
                        latest=$(ip netns exec ${namespace} wg show ${namespace}0 latest-handshakes | cut -f2 | sort -n | tail -n1)
                        (( $(date +%s) - ''${latest:-0} >= 300 ))
                      }
                      stale || exit 0
                      ip netns exec ${namespace} ping -c 3 -W 2 1.1.1.1 > /dev/null || true
                      if stale; then
                        echo "last handshake ''${latest:-never}, restarting" >&2
                        systemctl restart ${namespace}.service
                      fi
                    '';
                  };
                }
              ))
            ];
            systemd.timers = perNamespace (namespace: {
              "${namespace}-watch" = {
                wantedBy = [ "timers.target" ];
                timerConfig = {
                  OnActiveSec = "5min";
                  OnUnitActiveSec = "2min";
                };
              };
            });
          };
        }
      )
    ];
  };
}
