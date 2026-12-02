{ config, ... }:
let
  inherit (config.flake.modules.nixos) postgresql;
  inherit (config.fleet) domain;
  name = "jobsync";
  port = 3737;
  root = "/srv/jobsync";
  version = "1.2.2";
in
{
  flake.modules.nixos.jobsync =
    {
      config,
      lib,
      pkgs,
      ...
    }:
    let
      unit = "${config.virtualisation.oci-containers.backend}-${name}.service";
      secret = key: config.sops.placeholder."${name}-${key}";
    in
    {
      imports = [ postgresql ];
      sops = {
        secrets = lib.listToAttrs (
          map
            (key: {
              name = "${name}-${key}";
              value = {
                key = "${name}/${key}";
                restartUnits = [ unit ] ++ lib.optional (key == "database-password") "${name}-database.service";
              };
            })
            [
              "auth-secret"
              "encryption-key"
              "database-password"
            ]
        );
        templates."${name}-env" = {
          content = ''
            AUTH_SECRET=${secret "auth-secret"}
            ENCRYPTION_KEY=${secret "encryption-key"}
            DATABASE_URL=postgresql://${name}:${secret "database-password"}@127.0.0.1:5432/${name}
          '';
          restartUnits = [ unit ];
        };
      };
      services.postgresql = {
        ensureDatabases = [ name ];
        ensureUsers = [
          {
            inherit name;
            ensureDBOwnership = true;
          }
        ];
      };
      systemd.services = {
        "${name}-database" = {
          description = "Set the JobSync role's password from its secret";
          requires = [ "postgresql.target" ];
          after = [ "postgresql.target" ];
          requiredBy = [ unit ];
          before = [ unit ];
          path = [ config.services.postgresql.package ];
          serviceConfig = {
            Type = "oneshot";
            RemainAfterExit = true;
            User = "postgres";
            LoadCredential = "password:${config.sops.secrets."${name}-database-password".path}";
          };
          enableStrictShellChecks = true;
          script = ''
            psql --quiet --set ON_ERROR_STOP=1 --dbname=${name} <<'EOF'
            \set password `cat "$CREDENTIALS_DIRECTORY/password"`
            ALTER ROLE ${name} PASSWORD :'password';
            EOF
          '';
        };
        ${lib.removeSuffix ".service" unit} = {
          unitConfig.RequiresMountsFor = root;
          preStart = lib.mkBefore "install -d -m 0700 ${root}";
        };
      };
      virtualisation.podman.dns.openFirewall = false;
      virtualisation.oci-containers.containers.${name} = {
        image = "ghcr.io/gsync/jobsync:${version}";
        imageFile = pkgs.dockerTools.pullImage {
          imageName = "ghcr.io/gsync/jobsync";
          imageDigest = "sha256:cc6d55552621b2636e220d9a8e198a8f00bcc7eefb40791df7e3c38ebfc5238a";
          hash = "sha256-s3Lj7YNFNQimxucar9mO3Jzr/158Q1LHqljx/F1b3mQ=";
          finalImageTag = version;
          os = "linux";
          arch = "amd64";
        };
        environment = {
          NODE_ENV = "production";
          BUNDLED_DB = "0";
          NEXTAUTH_URL = "https://${name}.${domain}";
          AUTH_TRUST_HOST = "true";
          MCP_ENABLED = "false";
          TZ = config.time.timeZone;
        };
        environmentFiles = [ config.sops.templates."${name}-env".path ];
        volumes = [ "${root}:/data" ];
        networks = [ "host" ];
      };
      fleet.web.apps.${name}.port = port;
    };
}
