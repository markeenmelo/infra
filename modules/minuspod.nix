{ config, ... }:
let
  inherit (config.fleet) domain;
  port = 8000;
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
        imageDigest = "sha256:6afea5a8a73af86c05dab063066809992b5a743d0152ddd759eb27adf7ca29e9";
        hash = "sha256-rkjiROd05PDTsEZFfWyea76gMyFEZ2NeP/gv/q5FIDc=";
        finalImageTag = "2.104.30-cpu";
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
