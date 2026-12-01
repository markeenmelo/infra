{
  config,
  inputs,
  lib,
  ...
}:
let
  inherit (config.fleet) hosts;
  llama = {
    port = config.fleet.llamaPort;
    context = config.fleet.llamaContext;
  };
  tvs = {
    living-room-tv = "192.168.4.10";
    bedroom-fire-stick = "192.168.4.14";
  };
  resolvers = [
    "76.76.2.2"
    "76.76.10.2"
  ];
in
{
  flake.modules.nixos.agent-jail =
    { config, pkgs, ... }:
    let
      model = hosts.beast.tailnetAddress;
      models = (pkgs.formats.json { }).generate "pi-models.json" {
        providers.beast = {
          baseUrl = "http://${model}:${toString llama.port}/v1";
          api = "openai-completions";
          apiKey = "none";
          models = [
            {
              id = "default";
              name = "beast local";
              contextWindow = llama.context;
              maxTokens = llama.context / 4;
            }
          ];
        };
      };
      settings = (pkgs.formats.json { }).generate "pi-settings.json" {
        defaultProvider = "beast";
        defaultModel = "default";
        enableInstallTelemetry = false;
        compaction = {
          reserveTokens = llama.context / 4;
          keepRecentTokens = llama.context / 4;
        };
      };
      tools = [
        inputs.llm-agents.packages.${pkgs.stdenv.hostPlatform.system}.pi
        pkgs.android-tools
        pkgs.bash
        pkgs.coreutils
        pkgs.curl
        pkgs.findutils
        pkgs.gawk
        pkgs.gnugrep
        pkgs.gnused
        pkgs.less
        pkgs.ripgrep
      ];
      inside = pkgs.writeShellApplication {
        name = "agent-jail";
        runtimeInputs = [
          pkgs.bubblewrap
          pkgs.coreutils
          pkgs.passt
        ];
        text = ''
          home=$(realpath -e -- "$HOME")
          state=$home/.local/state/agent-jail
          here=$(pwd -P)
          binds=()
          refuse() {
            local hidden
            if [ "$1" = / ]; then
              echo "agent: / holds every path the jail hides" >&2
              exit 1
            fi
            for hidden in "$home" /run /persist /nix /etc /proc /sys /dev /tmp /var; do
              case $hidden/ in
                "$1"/*)
                  echo "agent: $1 holds $hidden, which the jail hides or provides" >&2
                  exit 1
                  ;;
              esac
            done
            case $1/ in
              "$home"/.* | /run/* | /persist/* | /nix/* | /etc/* | /proc/* | /sys/* | /dev/* | /tmp/* | /var/*)
                echo "agent: $1 sits in a path the jail hides or provides" >&2
                exit 1
                ;;
            esac
          }
          while [ $# -gt 0 ]; do
            case $1 in
              --phone)
                binds+=(--dev-bind /dev/bus/usb /dev/bus/usb --ro-bind /sys /sys)
                shift
                ;;
              --ro)
                path=$(realpath -e -- "$2")
                refuse "$path"
                case $here/ in
                  "$path"/*)
                    echo "agent: $path holds the project directory, which is writable" >&2
                    exit 1
                    ;;
                esac
                binds+=(--ro-bind "$path" "$path")
                shift 2
                ;;
              --)
                shift
                break
                ;;
              *) break ;;
            esac
          done
          refuse "$here"
          if [ -e "$here/.git" ]; then
            binds+=(--ro-bind "$here/.git" "$here/.git")
          fi
          mkdir -p "$state/.pi/agent"
          [ $# -gt 0 ] || set -- pi
          exec pasta --config-net --quiet --no-map-gw \
            --tcp-ports none --udp-ports none --tcp-ns none --udp-ns none -- \
            bwrap --unshare-all --share-net --die-with-parent --clearenv \
            --uid "$(id -u)" --gid "$(id -g)" \
            --proc /proc --dev /dev --tmpfs /tmp --tmpfs /run \
            --ro-bind ${builtins.storeDir} ${builtins.storeDir} --ro-bind /etc /etc \
            --ro-bind ${
              pkgs.writeText "resolv.conf" (lib.concatMapStrings (address: "nameserver ${address}\n") resolvers)
            } "$(readlink -f /etc/resolv.conf)" \
            --tmpfs "$home" --bind "$state" "$home" \
            --ro-bind ${models} "$home/.pi/agent/models.json" \
            --ro-bind ${settings} "$home/.pi/agent/settings.json" \
            --bind "$here" "$here" --chdir "$here" "''${binds[@]}" \
            --setenv HOME "$home" --setenv USER "$USER" --setenv TERM "''${TERM:-xterm}" \
            --setenv PATH ${lib.makeBinPath tools} --setenv LANG C.UTF-8 \
            --setenv SSL_CERT_FILE /etc/ssl/certs/ca-certificates.crt \
            --setenv PI_OFFLINE 1 \
            -- "$@"
        '';
      };
      private = "0.0.0.0/8 10.0.0.0/8 100.64.0.0/10 127.0.0.0/8 169.254.0.0/16 172.16.0.0/12 192.168.0.0/16 224.0.0.0/3 ::/0";
    in
    {
      environment.systemPackages = [
        (pkgs.writeShellApplication {
          name = "agent";
          runtimeInputs = [ pkgs.coreutils ];
          text = ''
            allow="${model}"
            if [ "''${1-}" = --tv ]; then
              allow="$allow ${lib.concatStringsSep " " (lib.attrValues tvs)}"
              shift
            fi
            exec sudo systemd-run --quiet --collect --pty --same-dir \
              --uid="$(id -u)" --gid="$(id -g)" \
              --property=IPAddressDeny="${private}" --property=IPAddressAllow="$allow" \
              --property=NoNewPrivileges=yes \
              --setenv=HOME="$HOME" --setenv=USER="$USER" --setenv=TERM="''${TERM:-xterm}" \
              ${lib.getExe inside} "$@"
          '';
        })
      ];
    };
}
