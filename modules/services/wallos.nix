{ config, inputs, ... }:
let
  inherit (config.fleet) domain;
  auth = "auth.${domain}";
  port = 8283;
  root = "/srv/wallos";
  uid = 366;
  jobs = {
    cleanupresettokens = "03:00";
    "generaterecommendations monthly" = "*-*-01 04:00";
    "generaterecommendations weekly" = "Mon 03:30";
    sendcancellationnotifications = "08:00";
    sendnotifications = "09:00";
    sendresetpasswordemails = "*:0/2";
    sendverificationemails = "*:0/2";
    storetotalyearlycost = "Mon 01:30";
    updateexchange = "02:00";
    updatenextpayment = "01:00";
  };
in
{
  flake.modules.nixos.wallos =
    {
      config,
      lib,
      pkgs,
      ...
    }:
    let
      php = pkgs.php83;
      wallos = pkgs.callPackage ../../pkgs/wallos.nix {
        src = inputs.wallos;
        dataDir = root;
      };
      pool = config.services.phpfpm.pools.wallos;
      callback = "https://wallos.${domain}/index.php";
      command =
        script:
        "${lib.getExe php} -d display_errors=stderr -d date.timezone=${config.time.timeZone} ${wallos}/endpoints/${script}";
      serviceConfig = lib.mkMerge [
        (import ./_sandboxed-service.nix)
        {
          Type = "oneshot";
          User = "wallos";
          WorkingDirectory = wallos;
          StandardOutput = "null";
          TimeoutStartSec = 300;
          ProtectSystem = "strict";
          ProtectHome = true;
          PrivateTmp = true;
          ReadWritePaths = [ root ];
        }
      ];
      dir = group: mode: {
        d = {
          user = "wallos";
          inherit group mode;
        };
      };
      unit = job: "wallos-${lib.replaceStrings [ " " ] [ "-" ] job}";
    in
    {
      users.users.wallos = {
        isSystemUser = true;
        group = "wallos";
        inherit uid;
      };
      users.groups.wallos.gid = uid;
      services.phpfpm.pools.wallos = {
        user = "wallos";
        phpPackage = php;
        phpEnv = {
          OIDC_ENABLED = "true";
          OIDC_PROVIDER_NAME = "Authelia";
          OIDC_DISABLE_PASSWORD_LOGIN = "true";
          OIDC_CLIENT_ID = "wallos";
          OIDC_CLIENT_SECRET = "$OIDC_CLIENT_SECRET";
          OIDC_AUTH_URL = "https://${auth}/api/oidc/authorization";
          OIDC_TOKEN_URL = "https://${auth}/api/oidc/token";
          OIDC_USERINFO_URL = "https://${auth}/api/oidc/userinfo";
          OIDC_REDIRECT_URL = callback;
          SSRF_ALLOWLIST = auth;
        };
        settings = {
          "listen.owner" = config.services.caddy.user;
          "pm" = "ondemand";
          "pm.max_children" = 15;
          "pm.max_requests" = 500;
          "catch_workers_output" = true;
          "php_admin_flag[display_errors]" = false;
          "php_admin_flag[log_errors]" = true;
          "php_admin_value[date.timezone]" = config.time.timeZone;
          "php_admin_value[error_log]" = "stderr";
          "php_admin_value[upload_max_filesize]" = "256M";
          "php_admin_value[post_max_size]" = "256M";
        };
      };
      services.caddy.virtualHosts.":${toString port}" = {
        logFormat = null;
        extraConfig = ''
          bind 127.0.0.1
          route {
            import identity
            import session
            @internal path_regexp (?i)(^/(\.|db/|includes/|migrations/)|^/images/uploads/logos/.*\.php|\.(db|db-journal|db-wal|db-shm|sqlite|sqlite3)$)
            respond @internal 403
            root * ${wallos}
            php_fastcgi unix/${pool.socket}
            file_server
          }
        '';
      };
      systemd = {
        tmpfiles.settings.wallos = {
          ${root} = dir config.services.caddy.group "0710";
          "${root}/db" = dir "wallos" "0700";
          "${root}/logos" = dir "wallos" "0755";
          "${root}/logos/avatars" = dir "wallos" "0755";
          "${root}/tmp" = dir "wallos" "0700";
        };
        services = lib.mkMerge [
          {
            phpfpm-wallos = {
              unitConfig.RequiresMountsFor = root;
              serviceConfig = {
                UMask = lib.mkForce "0022";
                EnvironmentFile = config.sops.templates."wallos.env".path;
              };
            };
            wallos-migrate = {
              description = "Create or migrate the Wallos database";
              requiredBy = [ "phpfpm-wallos.service" ];
              before = [ "phpfpm-wallos.service" ];
              unitConfig.RequiresMountsFor = root;
              serviceConfig = lib.mkMerge [
                serviceConfig
                {
                  RemainAfterExit = true;
                  ExecStartPre = [
                    "+${lib.getExe' config.systemd.package "systemd-tmpfiles"} --create --prefix=${root}"
                  ];
                  ExecStart = map command [
                    "cronjobs/createdatabase.php"
                    "db/migrate.php"
                  ];
                }
              ];
            };
          }
          (lib.mapAttrs' (
            job: _:
            let
              args = lib.splitString " " job;
            in
            lib.nameValuePair (unit job) {
              description = "Wallos job ${job}";
              requires = [ "wallos-migrate.service" ];
              after = [ "wallos-migrate.service" ];
              serviceConfig = lib.mkMerge [
                serviceConfig
                {
                  ExecStart = command "cronjobs/${lib.head args}.php ${toString (lib.tail args)}";
                }
              ];
            }
          ) jobs)
        ];
        timers = lib.mapAttrs' (
          job: calendar:
          lib.nameValuePair (unit job) {
            wantedBy = [ "timers.target" ];
            timerConfig = {
              OnCalendar = calendar;
              Persistent = true;
            };
          }
        ) jobs;
      };
      sops = {
        secrets.wallos-oidc-client-secret = {
          key = "wallos/oidc-client-secret";
          restartUnits = [ "phpfpm-wallos.service" ];
        };
        templates."wallos.env" = {
          content = "OIDC_CLIENT_SECRET='${config.sops.placeholder.wallos-oidc-client-secret}'";
          restartUnits = [ "phpfpm-wallos.service" ];
        };
      };
      fleet = {
        web.apps.wallos = { inherit port; };
        oidc.clients.wallos = {
          client_name = "Wallos";
          pkce = false;
          token_endpoint_auth_method = "client_secret_post";
          redirect_uris = [ callback ];
        };
      };
    };
}
