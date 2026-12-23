{ config, ... }:
let
  inherit (config.fleet) domain;
  port = 8000;
  claudePort = 8001;
  claudeApiPort = 8002;
  # host uids the wrapper's container ids map onto, so its root owns nothing on bastion and its egress can be matched
  claudeUidBase = 2000000000;
  root = "/srv/minuspod";
  uid = 364;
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
      image = pkgs.dockerTools.pullImage {
        imageName = "docker.io/ttlequals0/minuspod";
        imageDigest = "sha256:09eed90d883e4baf09707805e058e7cd76b9e7484fbd805169e7cefb859d39b9";
        hash = "sha256-qQrRrHBccx7xiv1coduc3UmmJbDkkW1CQLge3sK1B5o=";
        finalImageTag = "2.105.7-cpu";
        arch = "amd64";
      };
      claudeImage = pkgs.dockerTools.pullImage {
        imageName = "docker.io/ttlequals0/claude-code-openai-wrapper";
        imageDigest = "sha256:6a42d8b405e57a436305674103df8694c408deccb54dddfc26b85248d00448d2";
        hash = "sha256-uzLepB8/zS+yCSjAZQMsLeyHsEyMyC1YFEcE3t7JEeY=";
        finalImageTag = "2.15.0";
        arch = "amd64";
      };
    in
    {
      users.users.minuspod = {
        isSystemUser = true;
        group = "minuspod";
        inherit uid;
      };
      users.groups.minuspod.gid = uid;
      virtualisation.oci-containers.containers.minuspod = {
        imageFile = image;
        image = "${image.imageName}:${image.imageTag}";
        user = "${toString uid}:${toString uid}";
        environment = {
          TZ = config.time.timeZone;
          BASE_URL = "https://podcasts.${domain}";
          GUNICORN_BIND = "127.0.0.1:${toString port}";
          MINUSPOD_REQUIRE_AUTH = "true";
          MINUSPOD_TRUSTED_PROXY_COUNT = "1";
          LLM_PROVIDER = "openai-compatible";
          OPENAI_BASE_URL = "http://127.0.0.1:${toString claudeApiPort}/v1";
          OPENAI_MODEL = "claude-haiku-5-5";
          WHISPER_BACKEND = "parakeet";
          WHISPER_DEVICE = "cpu";
          WHISPER_LANGUAGE = "auto";
        };
        volumes = [ "${root}:/app/data" ];
        extraOptions = [
          "--network=host"
          "--cap-drop=all"
          "--security-opt=no-new-privileges"
          "--no-healthcheck"
        ];
      };
      virtualisation.oci-containers.containers.minuspod-claude = {
        imageFile = claudeImage;
        image = "${claudeImage.imageName}:${claudeImage.imageTag}";
        cmd = [
          "sh"
          "-c"
          "poetry run uvicorn src.main:app --host 127.0.0.1 --port ${toString claudePort} --workers 1 --no-access-log"
        ];
        environment = {
          CLAUDE_AUTH_METHOD = "cli";
          CLI_AUTH_PROBE_INTERVAL_SECONDS = "0";
          WRAPPER_QUOTA_PROBE_EVERY_N_REQUESTS = "0";
          DISABLE_UPDATES = "1";
          DISABLE_AUTOUPDATER = "1";
          CLAUDE_CODE_DISABLE_NONESSENTIAL_TRAFFIC = "1";
        };
        environmentFiles = [ config.sops.templates."minuspod-claude.env".path ];
        volumes = [
          "${pkgs.writeText "resolv.conf" "nameserver 127.0.0.53\n"}:/etc/resolv.conf:ro"
          "${import ./_claude-sealed-policy.nix pkgs "2.1.354"}:/etc/claude-code/managed-settings.json:ro"
        ];
        extraOptions = [
          "--network=host"
          "--uidmap=0:${toString claudeUidBase}:65536"
          "--gidmap=0:${toString claudeUidBase}:65536"
          "--cap-drop=all"
          "--security-opt=no-new-privileges"
          "--no-healthcheck"
          "--init"
        ];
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
            wrapper = "meta skuid ${toString claudeUidBase}-${toString (claudeUidBase + 65535)}";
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
      systemd.services.podman-minuspod = {
        wants = [ "podman-minuspod-claude.service" ];
        after = [ "podman-minuspod-claude.service" ];
        unitConfig.RequiresMountsFor = root;
        serviceConfig.ExecStartPre = [
          "+${lib.getExe' config.systemd.package "systemd-tmpfiles"} --create --prefix=${root}"
          "+${lib.getExe' pkgs.util-linux "setpriv"} --reuid=minuspod --regid=minuspod --clear-groups ${pkgs.writeShellScript "minuspod-encryption-key" ''
            set -eu
            key=${root}/.encryption_key
            [ ! -s "$key" ] || exit 0
            umask 077
            ${lib.getExe' pkgs.coreutils "head"} -c 32 /dev/urandom | ${lib.getExe' pkgs.coreutils "base64"} > "$key.new"
            ${lib.getExe' pkgs.coreutils "mv"} "$key.new" "$key"
          ''}"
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
          restartUnits = [ "podman-minuspod-claude.service" ];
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
