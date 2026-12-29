{ config, inputs, ... }:
let
  inherit (config.flake.modules.nixos) postgresql;
  inherit (config.fleet) domain;
  hostname = "fitness.${domain}";
  port = 3011;
  frontendPort = 3012;
  root = "/srv/sparkyfitness";
  uid = 365;
in
{
  flake.modules.nixos.sparkyfitness =
    {
      config,
      lib,
      pkgs,
      ...
    }:
    let
      cfg = config.services.sparkyfitness;
      backend = "127.0.0.1:${toString port}";
      pnpm = pkgs.pnpm_10;
      # shortcut: nixpkgs has no SparkyFitness package or module, so both come from upstream's tree; use nixpkgs' and drop the pin once it ships them
      build =
        file:
        (pkgs.callPackage "${inputs.sparkyfitness}/nix/${file}" {
          inherit pnpm;
          nodejs = pkgs.nodejs_26;
          fetchPnpmDeps = pkgs.fetchPnpmDeps.override { inherit pnpm; };
          pnpmConfigHook = pkgs.pnpmConfigHook.override { inherit pnpm; };
        }).overrideAttrs
          { doCheck = false; };
      secrets = [
        "db-password"
        "app-db-password"
        "encryption-key"
        "auth-secret"
        "oidc-client-secret"
      ];
    in
    {
      imports = [
        postgresql
        "${inputs.sparkyfitness}/nix/module.nix"
      ];
      services.sparkyfitness = {
        enable = true;
        backendPackage = build "backend.nix";
        frontendPackage = build "frontend.nix";
        inherit port;
        frontendUrl = "https://${hostname}";
        stateDir = root;
        logLevel = "WARN";
        environmentFile = config.sops.templates."sparkyfitness.env".path;
        nginx.enable = false;
        extraEnvironment = {
          TZ = config.time.timeZone;
          SPARKY_FITNESS_TRUSTED_PROXY_HOPS = "2";
          SPARKY_FITNESS_DISABLE_MAGIC_LINK_LOGIN = "true";
          SPARKY_FITNESS_DISABLE_EMAIL_LOGIN = "true";
          SPARKY_FITNESS_OIDC_AUTH_ENABLED = "true";
          SPARKY_FITNESS_OIDC_PROVIDER_SLUG = "authelia";
          SPARKY_FITNESS_OIDC_PROVIDER_NAME = "Authelia";
          SPARKY_FITNESS_OIDC_ISSUER_URL = "https://auth.${domain}";
          SPARKY_FITNESS_OIDC_CLIENT_ID = "sparkyfitness";
          SPARKY_FITNESS_OIDC_SCOPE = "openid email profile groups";
          SPARKY_FITNESS_OIDC_ADMIN_GROUP = "sparkyfitness-admins";
          SPARKY_FITNESS_OIDC_AUTO_REDIRECT = "true";
        };
      };
      services.postgresql.ensureDatabases = [ cfg.database.name ];
      users.users.${cfg.user}.uid = uid;
      users.groups.${cfg.group}.gid = uid;
      systemd.services = {
        sparkyfitness-db-init.after = [ "postgresql.target" ];
        sparkyfitness = {
          unitConfig.RequiresMountsFor = root;
          serviceConfig.ExecStartPre = lib.mkBefore [
            "+${lib.getExe' config.systemd.package "systemd-tmpfiles"} --create --prefix=${root}"
          ];
          wants = [
            "authelia-main.service"
            "caddy.service"
          ];
          after = [
            "authelia-main.service"
            "caddy.service"
          ];
        };
      };
      services.caddy.globalConfig = ''
        servers 127.0.0.1:${toString frontendPort} {
          trusted_proxies static 127.0.0.1/32
        }
      '';
      services.caddy.virtualHosts.":${toString frontendPort}" = {
        logFormat = null;
        extraConfig = ''
          bind 127.0.0.1
          route {
            import identity
            import session
            @restore path /api/admin/backup/restore
            request_body @restore {
              max_size 501MB
            }
            @foods path /api/foods/bls/bulk-import
            request_body @foods {
              max_size 51MB
            }
            @other not path /api/admin/backup/restore /api/foods/bls/bulk-import
            request_body @other {
              max_size 10MB
            }
            @signup path /api/auth/sign-up/* /api/auth/sign-in/magic-link /api/auth/magic-link/*
            handle @signup {
              respond 404
            }
            handle /api/* {
              reverse_proxy ${backend}
            }
            handle /uploads/* {
              reverse_proxy ${backend}
            }
            handle /mcp* {
              reverse_proxy ${backend} {
                flush_interval -1
              }
            }
            handle_path /health-data* {
              rewrite * /api/health-data{path}
              reverse_proxy ${backend}
            }
            handle /assets/* {
              root * ${cfg.frontendPackage}
              header Cache-Control "public, no-transform, immutable"
              file_server
            }
            handle {
              root * ${cfg.frontendPackage}
              header Cache-Control "no-cache, no-store, must-revalidate"
              try_files {path} /index.html
              file_server
            }
          }
        '';
      };
      sops = {
        secrets = lib.listToAttrs (
          map (
            name:
            lib.nameValuePair "sparkyfitness-${name}" {
              key = "sparkyfitness/${name}";
            }
          ) secrets
        );
        templates."sparkyfitness.env" = {
          content = ''
            SPARKY_FITNESS_DB_PASSWORD=${config.sops.placeholder.sparkyfitness-db-password}
            SPARKY_FITNESS_APP_DB_PASSWORD=${config.sops.placeholder.sparkyfitness-app-db-password}
            SPARKY_FITNESS_API_ENCRYPTION_KEY=${config.sops.placeholder.sparkyfitness-encryption-key}
            BETTER_AUTH_SECRET=${config.sops.placeholder.sparkyfitness-auth-secret}
            SPARKY_FITNESS_OIDC_CLIENT_SECRET=${config.sops.placeholder.sparkyfitness-oidc-client-secret}
          '';
          restartUnits = [
            "sparkyfitness-db-init.service"
            "sparkyfitness.service"
          ];
        };
      };
      fleet = {
        web.apps.fitness.port = frontendPort;
        loopbackGuards.sparkyfitness = {
          ports = [ port ];
          users = [ config.services.caddy.user ];
        };
        oidc.clients.sparkyfitness = {
          client_name = "SparkyFitness";
          token_endpoint_auth_method = "client_secret_post";
          redirect_uris = [ "https://${hostname}/api/auth/sso/callback/authelia" ];
          scopes = [
            "openid"
            "profile"
            "email"
            "groups"
          ];
        };
      };
    };
}
