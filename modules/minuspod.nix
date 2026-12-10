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
        imageDigest = "sha256:0c3cb9ee833936c0aff59f3c3043f6586919c045ab4c24b6ae26b5e68d8d3a30";
        hash = "sha256-Z/6CgqM6BgQwkPBjHSxbMeNo5JDD0lyeU30iLOmul/4=";
        finalImageTag = "2.104.17-cpu";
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
