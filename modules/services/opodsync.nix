{
  config,
  inputs,
  lib,
  ...
}:
let
  inherit (config.fleet) domain;
  port = 8284;
  root = "/srv/opodsync";
  uid = 368;
  followsRoot = "/srv/podcast-follows";
  followsUid = 369;
  # shortcut: nixpkgs has no oPodSync package or module, so this runs the pin's source; use nixpkgs' once it ships them, and drop the pin once the check's schema and homepage.nix's icon come from there
  server = "${inputs.opodsync}/server";
  follows = ../../assets/podcast-follows.py;
in
{
  perSystem =
    { pkgs, ... }:
    {
      checks.podcast-follows = pkgs.runCommand "podcast-follows" { } ''
        ${lib.getExe pkgs.python3} ${../../assets/podcast-follows-test.py} ${follows} ${server}/sql/schema.sql
        touch $out
      '';
    };

  flake.modules.nixos.opodsync =
    {
      config,
      lib,
      pkgs,
      ...
    }:
    let
      pool = config.services.phpfpm.pools.opodsync;
      settings = pkgs.writeText "opodsync-settings.php" ''
        <?php
        namespace OPodSync;
        const BASE_URL = 'https://podsync.${domain}/';
        const DATA_ROOT = '${root}';
        const ENABLE_SUBSCRIPTIONS = false;
        const DISABLE_USER_METADATA_UPDATE = true;
        const ERRORS_SHOW = false;
        const TITLE = 'Podcast sync';
      '';
    in
    {
      users.users = {
        opodsync = {
          isSystemUser = true;
          group = "opodsync";
          inherit uid;
        };
        podcast-follows = {
          isSystemUser = true;
          group = "podcast-follows";
          extraGroups = [ "opodsync" ];
          uid = followsUid;
        };
      };
      users.groups = {
        opodsync.gid = uid;
        podcast-follows.gid = followsUid;
      };
      services.phpfpm.pools.opodsync = {
        user = "opodsync";
        settings = {
          "listen.owner" = config.services.caddy.user;
          "pm" = "ondemand";
          "pm.max_children" = 4;
          "php_admin_value[auto_prepend_file]" = "${settings}";
        };
      };
      services.caddy.virtualHosts.":${toString port}" = {
        logFormat = null;
        extraConfig = ''
          bind 127.0.0.1
          route {
            import identity
            import session
            @internal path /lib/* /sql/* /templates/* /_inc.php
            respond @internal 404
            root * ${server}
            php_fastcgi unix/${pool.socket}
            file_server
          }
        '';
      };
      systemd = {
        tmpfiles.settings.opodsync = {
          ${root}.d = {
            user = "opodsync";
            group = "opodsync";
            mode = "0750";
          };
          ${followsRoot}.d = {
            user = "podcast-follows";
            group = "podcast-follows";
            mode = "0700";
          };
        };
        services.phpfpm-opodsync = {
          unitConfig.RequiresMountsFor = root;
          serviceConfig.ExecStartPre = [
            "${lib.getExe' config.systemd.package "systemd-tmpfiles"} --create --prefix=${root} --prefix=${followsRoot}"
          ];
        };
        services.podcast-follows = {
          description = "Add shows followed in a podcast app to MinusPod and delete unfollowed ones";
          after = [ "minuspod.service" ];
          unitConfig = {
            RequiresMountsFor = [
              root
              followsRoot
            ];
            ConditionPathExists = "${followsRoot}/follows.json";
          };
          environment = {
            MINUSPOD_API = "http://127.0.0.1:${toString config.fleet.web.apps.podcasts.port}/api/v1";
            MINUSPOD_FEEDS = "https://podcasts.${domain}/";
            OPODSYNC_DATABASE = "${root}/data.sqlite";
            FOLLOWS_STATE = "${followsRoot}/follows.json";
          };
          serviceConfig = lib.mkMerge [
            (import ./_sandboxed-service.nix)
            {
              Type = "oneshot";
              User = "podcast-follows";
              ExecStart = "${lib.getExe pkgs.python3} ${follows}";
              ProtectSystem = "strict";
              ProtectHome = true;
              PrivateTmp = true;
              ReadWritePaths = [ followsRoot ];
            }
          ];
        };
        timers.podcast-follows = {
          wantedBy = [ "timers.target" ];
          timerConfig.OnCalendar = "*:0/2";
        };
      };
      fleet.web.apps = {
        podsync = {
          inherit port;
          localClients = [
            "minuspod"
            "root"
          ];
        };
        podcasts.localClients = [ "podcast-follows" ];
      };
    };
}
