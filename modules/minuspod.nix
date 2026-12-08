{ config, ... }:
let
  inherit (config.fleet) domain;
  port = 8000;
  root = "/srv/minuspod";
  uid = 364;
in
{
  flake.modules.nixos.minuspod =
    { config, lib, ... }:
    {
      users.users.minuspod = {
        isSystemUser = true;
        group = "minuspod";
        inherit uid;
      };
      users.groups.minuspod.gid = uid;
      virtualisation.oci-containers.containers.minuspod = {
        # 2.104.13-cpu, linux/amd64
        image = "docker.io/ttlequals0/minuspod@sha256:7760269fc921803527465769dcb146241a3f12d7a70307df8d361bf908571b16";
        user = "${toString uid}:${toString uid}";
        environment = {
          TZ = config.time.timeZone;
          BASE_URL = "https://podcasts.${domain}";
          GUNICORN_BIND = "127.0.0.1:${toString port}";
          MINUSPOD_REQUIRE_AUTH = "true";
          MINUSPOD_TRUSTED_PROXY_COUNT = "1";
          LLM_PROVIDER = "anthropic";
          ANTHROPIC_BASE_URL = "https://api.minimax.io/anthropic";
          OPENAI_MODEL = "MiniMax-M4";
          WHISPER_BACKEND = "parakeet";
          WHISPER_DEVICE = "cpu";
          WHISPER_LANGUAGE = "auto";
        };
        environmentFiles = [ config.sops.templates."minuspod.env".path ];
        volumes = [ "${root}:/app/data" ];
        extraOptions = [
          "--network=host"
          "--cap-drop=all"
          "--security-opt=no-new-privileges"
          "--no-healthcheck"
        ];
      };
      systemd.services.podman-minuspod = {
        unitConfig.RequiresMountsFor = root;
        serviceConfig.ExecStartPre = [
          "+${lib.getExe' config.systemd.package "systemd-tmpfiles"} --create --prefix=${root}"
        ];
      };
      systemd.tmpfiles.settings.minuspod.${root}.d = {
        user = "minuspod";
        group = "minuspod";
        mode = "0700";
      };
      sops = {
        secrets.minuspod-minimax-key = {
          key = "agents/minimax-api-key";
          sopsFile = ../secrets/shared/agents.yaml;
        };
        templates."minuspod.env" = {
          content = "ANTHROPIC_API_KEY=${config.sops.placeholder.minuspod-minimax-key}";
          restartUnits = [ "podman-minuspod.service" ];
        };
      };
      fleet = {
        web.apps.podcasts = { inherit port; };
        loopbackGuards.minuspod = {
          ports = [ port ];
          users = [
            config.services.caddy.user
            "root"
          ];
        };
      };
    };
}
