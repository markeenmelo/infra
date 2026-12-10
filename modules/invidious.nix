{ config, ... }:
let
  inherit (config.fleet) domain;
  inherit (config.flake.modules.nixos) postgresql;
  port = 3002;
  companionPort = 8282;
  keys = "/var/lib/invidious-companion";
  hostname = "youtube.${domain}";
in
{
  flake.modules.homeManager.desktop.programs.zen-browser.policies."3rdparty".Extensions."uBlock0@raymondhill.net".toOverwrite.filters =
    [
      "${hostname}##:matches-path(/feed/subscriptions) .pure-u-md-1-4:has(.bottom-right-overlay):not(:has(p.length))"
    ];

  flake.modules.nixos.invidious =
    { config, pkgs, ... }:
    let
      user = "invidious";
      companionImage = pkgs.dockerTools.pullImage {
        imageName = "quay.io/invidious/invidious-companion";
        imageDigest = "sha256:e433fc3981c230dfaadd242c9d0dd2b32633c3316e439a876ff3ef403ec37da4";
        hash = "sha256-DYnaYUhVpx+0ciEN4eLkMwrdL/Aw6UReYkUwS84ucvE=";
        finalImageTag = "2476628";
        arch = "amd64";
      };
    in
    {
      imports = [ postgresql ];
      users.users.${user} = {
        isSystemUser = true;
        group = user;
        uid = 363;
      };
      users.groups.${user}.gid = 363;
      services.invidious = {
        enable = true;
        inherit port;
        address = "127.0.0.1";
        domain = hostname;
        extraSettingsFile = "${keys}/settings.json";
        # shortcut: registration is open to the LAN and the tailnet, set registration_enabled = false once the household's accounts exist
        settings = {
          https_only = true;
          external_port = 443;
          invidious_companion = [
            { private_url = "http://127.0.0.1:${toString companionPort}/companion"; }
          ];
        };
      };
      virtualisation.oci-containers.containers.invidious-companion = {
        imageFile = companionImage;
        image = "${companionImage.imageName}:${companionImage.imageTag}";
        environment = {
          HOST = "127.0.0.1";
          PORT = toString companionPort;
        };
        environmentFiles = [ "${keys}/env" ];
        extraOptions = [
          "--network=host"
          "--read-only"
          "--tmpfs=/var/tmp"
          "--cap-drop=all"
          "--security-opt=no-new-privileges"
          "--no-healthcheck"
        ];
      };
      systemd.services = {
        invidious-companion-key = {
          description = "Generate the key Invidious and its companion share";
          unitConfig.RequiresMountsFor = keys;
          requiredBy = [
            "invidious.service"
            "podman-invidious-companion.service"
          ];
          before = [
            "invidious.service"
            "podman-invidious-companion.service"
          ];
          serviceConfig = {
            Type = "oneshot";
            RemainAfterExit = true;
            UMask = "0027";
          };
          enableStrictShellChecks = true;
          script = ''
            [ -s ${keys}/settings.json ] && [ -s ${keys}/env ] && exit 0
            key=$(head -c 512 /dev/urandom | LC_ALL=C tr -dc A-Za-z0-9 | cut -c 1-16)
            printf 'SERVER_SECRET_KEY=%s\n' "$key" > ${keys}/env.new
            printf '{"invidious_companion_key":"%s"}\n' "$key" > ${keys}/settings.json.new
            chgrp ${user} ${keys}/settings.json.new
            mv ${keys}/env.new ${keys}/env
            mv ${keys}/settings.json.new ${keys}/settings.json
          '';
        };
      };
      preservation.preserveAt."/persist".directories = [
        {
          directory = keys;
          user = "root";
          group = user;
          mode = "0750";
        }
        {
          directory = "/var/lib/private/invidious";
          configureParent = true;
          parent.mode = "0700";
        }
      ];
      fleet = {
        web.apps.youtube = { inherit port; };
        loopbackGuards = {
          invidious = {
            ports = [ port ];
            users = [ config.services.caddy.user ];
          };
          invidious-companion = {
            ports = [ companionPort ];
            users = [ user ];
          };
        };
      };
    };
}
