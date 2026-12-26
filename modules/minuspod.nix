{ config, inputs, ... }:
let
  inherit (config.fleet) domain;
  port = 8000;
  claudePort = 8001;
  claudeApiPort = 8002;
  root = "/srv/minuspod";
  uid = 364;
  claudeUid = 371;
in
{
  flake.modules.nixos.minuspod =
    {
      config,
      lib,
      pkgs,
      ...
    }:
    let
      # shortcut: nothing moves this version; bump it by hand once _claude-sealed-policy.nix is read against a newer one
      claude = pkgs.claude-code.override {
        manifest = {
          version = "2.1.354";
          platforms.linux-x64 = {
            binary = "claude.zst";
            checksum = "0c55b4b22dc71e21a9083c3850a413c9659d820ef7fd56dd3faaacd463317b3b";
          };
        };
      };
      wrapper = pkgs.callPackage ../pkgs/claude-code-openai-wrapper.nix {
        src = inputs.claude-code-openai-wrapper;
        claude-code = claude;
      };
    in
    {
      nixpkgs.config.allowUnfreePackages = [ "claude-code" ];
      users = {
        users = {
          minuspod = { inherit uid; };
          minuspod-claude = {
            isSystemUser = true;
            group = "minuspod-claude";
            uid = claudeUid;
          };
        };
        groups = {
          minuspod.gid = uid;
          minuspod-claude.gid = claudeUid;
        };
      };
      services.minuspod = {
        enable = true;
        package = pkgs.callPackage ../pkgs/minuspod.nix {
          src = inputs.minuspod;
          onnx-asr-src = inputs.onnx-asr;
        };
        inherit port;
        baseUrl = "https://podcasts.${domain}";
        environment = {
          TZ = config.time.timeZone;
          MINUSPOD_REQUIRE_AUTH = "true";
          MINUSPOD_TRUSTED_PROXY_COUNT = "1";
          LLM_PROVIDER = "openai-compatible";
          OPENAI_BASE_URL = "http://127.0.0.1:${toString claudeApiPort}/v1";
          OPENAI_MODEL = "claude-haiku-5-5";
          WHISPER_BACKEND = "parakeet";
          WHISPER_DEVICE = "cpu";
          WHISPER_LANGUAGE = "auto";
          RETENTION_PERIOD = "1440";
          ORT_LOG_LEVEL = "3";
          MALLOC_ARENA_MAX = "2";
          OPENBLAS_NUM_THREADS = "1";
        };
      };
      services.caddy.virtualHosts.":${toString claudeApiPort}" = {
        logFormat = null;
        extraConfig = ''
          bind 127.0.0.1
          route {
            import identity
            import session
            @api path /v1/chat/completions /v1/models
            handle @api {
              reverse_proxy 127.0.0.1:${toString claudePort} {
                flush_interval -1
              }
            }
            handle {
              abort
            }
          }
        '';
      };
      networking.nftables.tables.minuspod-claude = {
        family = "inet";
        content =
          let
            wrapper = "meta skuid ${toString claudeUid}";
            app = "meta skuid ${toString uid}";
          in
          ''
            chain output {
              type filter hook output priority -150; policy accept;
              ${wrapper} ct state established,related accept
              ${wrapper} oifname "lo" ip daddr 127.0.0.53 meta l4proto { tcp, udp } th dport 53 accept
              ${wrapper} ip daddr { 160.79.104.0/23, 153.61.224.0/22 } tcp dport 443 accept
              ${wrapper} ip6 daddr 2607:6bc0::/48 tcp dport 443 accept
              ${wrapper} reject
              ${app} oifname "lo" ct state established,related accept
              ${app} oifname "lo" ip daddr 127.0.0.53 meta l4proto { tcp, udp } th dport 53 accept
              ${app} oifname "lo" tcp dport { ${toString claudeApiPort}, ${toString config.fleet.web.apps.podsync.port} } accept
              ${app} oifname "lo" reject
            }
          '';
      };
      systemd.services.minuspod = {
        wants = [ "minuspod-claude.service" ];
        after = [ "minuspod-claude.service" ];
        unitConfig.RequiresMountsFor = root;
        serviceConfig = {
          BindPaths = [ "${root}:${config.systemd.services.minuspod.environment.DATA_DIR}" ];
          SystemCallErrorNumber = "EPERM";
          ExecStartPre = [
            "+${lib.getExe' config.systemd.package "systemd-tmpfiles"} --create --prefix=${root}"
            (pkgs.writeShellScript "minuspod-encryption-key" ''
              set -eu
              key=$DATA_DIR/.encryption_key
              [ ! -s "$key" ] || exit 0
              umask 077
              ${lib.getExe' pkgs.coreutils "head"} -c 32 /dev/urandom | ${lib.getExe' pkgs.coreutils "base64"} > "$key.new"
              ${lib.getExe' pkgs.coreutils "mv"} "$key.new" "$key"
            '')
          ];
        };
      };
      systemd.services.minuspod-claude = {
        description = "OpenAI-compatible API over Claude Code for MinusPod";
        wantedBy = [ "multi-user.target" ];
        environment = {
          HOME = "/tmp";
          CLAUDE_AUTH_METHOD = "cli";
          CLI_AUTH_PROBE_INTERVAL_SECONDS = "0";
          WRAPPER_QUOTA_PROBE_EVERY_N_REQUESTS = "0";
          DISABLE_UPDATES = "1";
          DISABLE_AUTOUPDATER = "1";
          CLAUDE_CODE_DISABLE_NONESSENTIAL_TRAFFIC = "1";
        };
        confinement.enable = true;
        serviceConfig = lib.mkMerge [
          (import ./_sandboxed-service.nix)
          {
            User = "minuspod-claude";
            ExecStart = "${lib.getExe wrapper} --host 127.0.0.1 --port ${toString claudePort} --workers 1 --no-access-log";
            EnvironmentFile = config.sops.templates."minuspod-claude.env".path;
            BindReadOnlyPaths = [
              "${pkgs.writeText "resolv.conf" "nameserver 127.0.0.53\n"}:/etc/resolv.conf"
              "${pkgs.cacert}/etc/ssl/certs/ca-bundle.crt:/etc/ssl/certs/ca-certificates.crt"
              "${import ./_claude-sealed-policy.nix pkgs claude.version}:/etc/claude-code/managed-settings.json"
            ];
            NoNewPrivileges = true;
            SystemCallErrorNumber = "EPERM";
            Restart = "on-failure";
          }
        ];
      };
      systemd.tmpfiles.settings.minuspod.${root}.d = {
        user = "minuspod";
        group = "minuspod";
        mode = "0700";
      };
      sops = {
        secrets.minuspod-claude-token = {
          key = "agents/claude-token";
          sopsFile = ../secrets/shared/agents.yaml;
        };
        templates."minuspod-claude.env" = {
          content = "CLAUDE_CODE_OAUTH_TOKEN=${config.sops.placeholder.minuspod-claude-token}";
          restartUnits = [ "minuspod-claude.service" ];
        };
      };
      fleet = {
        web.apps.podcasts = {
          inherit port;
          localClients = [ "root" ];
        };
        loopbackGuards.minuspod-claude = {
          ports = [ claudePort ];
          users = [
            config.services.caddy.user
            "root"
          ];
        };
        loopbackGuards.minuspod-claude-api = {
          ports = [ claudeApiPort ];
          users = [
            "minuspod"
            "root"
          ];
        };
      };
    };
}
