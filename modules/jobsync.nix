{ config, ... }:
let
  inherit (config.flake.modules.nixos) postgresql;
  inherit (config.fleet) domain hosts;
  name = "jobsync";
  port = 3737;
  root = "/srv/jobsync";
  version = "1.2.2";
  subnet = "10.88.0.0/16";
  gateway = "10.88.0.1";
  bridge = "podman0";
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
      # the image's nextjs ids, which own the resumes after the entrypoint's chown
      users.users.${name} = {
        isSystemUser = true;
        uid = 1001;
        group = name;
      };
      users.groups.${name}.gid = 1001;
      sops = {
        secrets = lib.mkMerge [
          (lib.listToAttrs (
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
          ))
          {
            "${name}-openai-compatible-api-key" = {
              sopsFile = ../secrets/shared/agents.yaml;
              key = "agents/minimax-api-key";
              restartUnits = [ unit ];
            };
          }
        ];
        templates."${name}-env" = {
          content = ''
            AUTH_SECRET=${secret "auth-secret"}
            ENCRYPTION_KEY=${secret "encryption-key"}
            DATABASE_URL=postgresql://${name}:${secret "database-password"}@${gateway}:${toString config.services.postgresql.settings.port}/${name}
            OPENAI_COMPATIBLE_API_KEY=${secret "openai-compatible-api-key"}
          '';
          restartUnits = [ unit ];
        };
      };
      services.postgresql = {
        enableTCPIP = true;
        ensureDatabases = [ name ];
        authentication = "host ${name} ${name} ${subnet} scram-sha-256\n";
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
          requires = [ "nftables.service" ];
          after = [ "nftables.service" ];
          unitConfig.RequiresMountsFor = root;
          preStart = lib.mkBefore "install -d -m 0700 ${root}";
        };
      };
      virtualisation.podman = {
        dns.openFirewall = false;
        defaultNetwork.settings = {
          network_interface = bridge;
          subnets = [ { inherit subnet gateway; } ];
        };
      };
      networking = {
        firewall.interfaces.${bridge}.allowedTCPPorts = [ config.services.postgresql.settings.port ];
        nftables.tables.${name} = {
          family = "inet";
          content = ''
            chain input {
              type filter hook input priority filter - 1; policy accept;
              iifname "${bridge}" tcp dport ${toString config.services.postgresql.settings.port} accept
              iifname "${bridge}" ct state new drop
            }
            chain forward {
              type filter hook forward priority filter; policy accept;
              iifname "${bridge}" ip daddr ${
                hosts.${config.networking.hostName}.lan.gateway
              } meta l4proto { tcp, udp } th dport 53 accept
              iifname "${bridge}" ip daddr { 10.0.0.0/8, 100.64.0.0/10, 169.254.0.0/16, 172.16.0.0/12, 192.168.0.0/16 } reject
            }
          '';
        };
      };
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
          MCP_ENABLED = "true";
          OPENAI_COMPATIBLE_BASE_URL = "https://api.minimax.io/v1";
          TZ = config.time.timeZone;
        };
        environmentFiles = [ config.sops.templates."${name}-env".path ];
        volumes = [ "${root}:/data" ];
        ports = [ "127.0.0.1:${toString port}:${toString port}" ];
        capabilities = {
          ALL = false;
          CHOWN = true;
          DAC_OVERRIDE = true;
          FOWNER = true;
          SETUID = true;
          SETGID = true;
        };
        extraOptions = [ "--security-opt=no-new-privileges" ];
      };
      fleet.web.apps.${name}.port = port;
    };
}
