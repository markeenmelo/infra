{ config, inputs, ... }:
let
  inherit (config.fleet) domain;
  port = 8000;
  root = "/srv/minuspod";
  uid = 364;
  hostname = "podcasts.${domain}";
in
{
  flake.modules.nixos.minuspod =
    {
      config,
      lib,
      pkgs,
      ...
    }:
    {
      users = {
        users.minuspod = { inherit uid; };
        groups.minuspod.gid = uid;
      };
      services.minuspod = {
        enable = true;
        package = pkgs.callPackage ../../pkgs/minuspod.nix {
          src = inputs.minuspod;
          onnx-asr-src = inputs.onnx-asr;
        };
        inherit port;
        baseUrl = "https://${hostname}";
        environment = {
          TZ = config.time.timeZone;
          MINUSPOD_TRUSTED_PROXY_COUNT = "1";
          LLM_PROVIDER = "anthropic";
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
      networking.nftables.tables.minuspod = {
        family = "inet";
        content =
          let
            app = "meta skuid ${toString uid}";
          in
          ''
            chain output {
              type filter hook output priority -150; policy accept;
              ${app} oifname "lo" ct state established,related accept
              ${app} oifname "lo" ip daddr 127.0.0.53 meta l4proto { tcp, udp } th dport 53 accept
              ${app} oifname "lo" tcp dport ${toString config.fleet.web.apps.podsync.port} accept
              ${app} oifname "lo" reject
            }
          '';
      };
      systemd.services.minuspod = {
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
      systemd.tmpfiles.settings.minuspod.${root}.d = {
        user = "minuspod";
        group = "minuspod";
        mode = "0700";
      };
      fleet.web.apps.podcasts = {
        inherit port;
        forwardAuth = true;
      };
      services.authelia.instances.main.settings.access_control.rules = [
        {
          domain = [ hostname ];
          resources = [
            "^/[A-Za-z0-9_-]+(\\?.*)?$"
            "^/[A-Za-z0-9_-]+/cover-minuspod[A-Za-z0-9_-]*\\.jpg(\\?.*)?$"
            "^/episodes(/[A-Za-z0-9_-][A-Za-z0-9_.-]*)+(\\?.*)?$"
            "^/api/v1/feeds/[A-Za-z0-9_-]+/artwork(\\?.*)?$"
          ];
          methods = [
            "GET"
            "HEAD"
          ];
          policy = "bypass";
        }
        {
          domain = [ hostname ];
          subject = [ "user:marcos" ];
          policy = "two_factor";
        }
      ];
    };
}
