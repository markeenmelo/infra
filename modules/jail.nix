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
  keys = import ./_agent-keys.nix;
in
{
  flake.modules.nixos.agent-jail =
    { config, pkgs, ... }:
    let
      socket = lib.findFirst (lib.hasPrefix "/") null (
        config.systemd.sockets.llama-proxy.listenStreams or [ ]
      );
      model = if socket == null then hosts.beast.tailnetAddress else "127.0.0.1";
      keyBinds = lib.concatMapStringsSep " " (
        name: "--ro-bind ${config.sops.secrets."agent-${name}".path} /run/keys/${name}"
      ) (lib.attrNames keys);
      withKeys = pkgs.writeShellScript "agent-keys" ''
        ${lib.concatStrings (
          lib.mapAttrsToList (name: variable: ''
            ${variable}=$(cat /run/keys/${name})
            export ${variable}
          '') keys
        )}
        exec "$@"
      '';
      forward = pkgs.writeShellScript "agent-model" ''
        ${lib.getExe pkgs.socat} TCP-LISTEN:${toString llama.port},bind=127.0.0.1,fork,reuseaddr UNIX-CONNECT:/run/llama.sock &
        for _ in 1 2 3 4 5 6 7 8 9 10; do
          (exec 3<> /dev/tcp/127.0.0.1/${toString llama.port}) 2> /dev/null && break
          sleep 0.1
        done
        exec "$@"
      '';
      models = (pkgs.formats.json { }).generate "pi-models.json" {
        providers.beast = import ./_pi-beast.nix {
          host = model;
          inherit (llama) port context;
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
        inputs.llm-agents.packages.${pkgs.stdenv.hostPlatform.system}.claude-code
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
          command=pi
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
              --claude)
                command=claude
                state=$home/.local/state/agent-jail-claude
                shift
                ;;
              --ro)
                path=$(realpath -e -- "$2")
                refuse "$path"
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
          mkdir -p "$state/.pi/agent" "$state/.claude"
          [ $# -gt 0 ] || set -- "$command"
          exec pasta --config-net --quiet --no-map-gw --dns none \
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
            --ro-bind ${builtins.toFile "claude-settings.json" "{}"} "$home/.claude/settings.json" \
            ${lib.optionalString (socket != null) "--bind ${socket} /run/llama.sock"} ${keyBinds} \
            --ro-bind "$here" "$here" --chdir "$here" "''${binds[@]}" \
            --setenv HOME "$home" --setenv USER "$USER" --setenv TERM "''${TERM:-xterm}" \
            --setenv PATH ${lib.makeBinPath tools} --setenv LANG C.UTF-8 \
            --setenv SSL_CERT_FILE /etc/ssl/certs/ca-certificates.crt \
            --setenv DISABLE_AUTOUPDATER 1 --setenv CLAUDE_CODE_DISABLE_NONESSENTIAL_TRAFFIC 1 \
            --setenv PI_OFFLINE 1 --setenv __NIXOS_SET_ENVIRONMENT_DONE 1 --setenv __ETC_PROFILE_DONE 1 \
            -- ${lib.optionalString (socket != null) forward} ${withKeys} "$@"
        '';
      };
      private = "0.0.0.0/8 10.0.0.0/8 100.64.0.0/10 127.0.0.0/8 169.254.0.0/16 172.16.0.0/12 192.168.0.0/16 224.0.0.0/3 ::/0";
    in
    {
      sops.secrets = lib.mapAttrs' (
        name: _:
        lib.nameValuePair "agent-${name}" {
          sopsFile = ../secrets/shared/agents.yaml;
          key = "agents/${name}";
          owner = "marcos";
          group = config.users.users.marcos.group;
        }
      ) keys;
      environment.etc."claude-code/managed-settings.json".text = builtins.toJSON {
        permissions.disableBypassPermissionsMode = "disable";
        allowManagedPermissionRulesOnly = true;
        allowManagedHooksOnly = true;
        disableAllHooks = true;
        allowManagedMcpServersOnly = true;
        allowedMcpServers = [ ];
      };
      environment.systemPackages = [
        (pkgs.writeShellApplication {
          name = "agent";
          runtimeInputs = [ pkgs.coreutils ];
          text = ''
            allow="127.0.0.0/8 ::1/128${lib.optionalString (socket == null) " ${model}"}"
            args=()
            while [ $# -gt 0 ]; do
              case $1 in
                -h | --help)
                  cat <<'HELP'
            Usage: agent [--claude] [--tv] [--phone] [--ro PATH]... [-- COMMAND...]

            Runs pi, on beast's local model by default, or Claude Code with --claude,
            in a jail started in the current directory, with the agents guest's Claude
            token and pi provider keys.
            The jail sees that directory and each --ro PATH read-only, and writes only
            in its own home, which is ~/.local/state/agent-jail outside, or
            ~/.local/state/agent-jail-claude with --claude, so a session without
            Claude Code's prompts cannot leave files the next Claude session runs.
            Read files there by path; do not cd into it, since the agent wrote it.

              --claude    run Claude Code instead of pi; its permission prompts cannot
                          be turned off
              --tv        also reach the televisions, for adb
              --phone     also reach every USB device you can open, for adb to a phone;
                          unplug security keys first
              --ro PATH   also see PATH, read-only; may repeat
              COMMAND     run this instead of pi, e.g. agent -- adb devices

            It reaches the internet and beast's model, nothing else on the tailnet or
            the home networks. The agent can read those keys and send them out;
            rotate them if in doubt. It asks for the sudo password to start. It refuses
            to start in or above the home's hidden directories, /tmp and system paths.
            HELP
                  exit 0
                  ;;
                --tv)
                  allow="$allow ${lib.concatStringsSep " " (lib.attrValues tvs)}"
                  shift
                  ;;
                --phone | --claude)
                  args+=("$1")
                  shift
                  ;;
                --ro)
                  args+=("$1" "$2")
                  shift 2
                  ;;
                --)
                  args+=("$@")
                  break
                  ;;
                -*)
                  echo "agent: unknown option $1; see agent --help" >&2
                  exit 2
                  ;;
                *)
                  args+=(-- "$@")
                  break
                  ;;
              esac
            done
            exec sudo systemd-run --quiet --collect --pty --same-dir \
              --uid="$(id -u)" --gid="$(id -g)" \
              --property=IPAddressDeny="${private}" --property=IPAddressAllow="$allow" \
              --setenv=HOME="$HOME" --setenv=USER="$USER" --setenv=TERM="''${TERM:-xterm}" \
              ${lib.getExe inside} "''${args[@]}"
          '';
        })
      ];
    };
}
