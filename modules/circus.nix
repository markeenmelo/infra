{
  config,
  inputs,
  lib,
  ...
}:
let
  inherit (config.fleet)
    domain
    hosts
    garagePort
    circusPort
    circusRpcPort
    circusAgents
    ;
  bastion = hosts.bastion.tailnetAddress;
  # public half of circus/signing-key in secrets/hosts/bastion.yaml
  signingKey = "bastion-circus-1:J0WoRIcxZBBaTQ8QVcD5+QMpZYQ+qy0c30ouNlglQHY=";
  cache = "http://${bastion}:${toString circusPort}/nix-cache";
  dashboard = "https://ci.${domain}";
  callback = "${dashboard}/api/v1/auth/oidc/authelia/callback";
  scopes = [
    "openid"
    "profile"
    "email"
    "groups"
  ];
  gigabytes = n: n * 1000 * 1000 * 1000;
in
{
  options.fleet = {
    circusPort = lib.mkOption {
      type = lib.types.port;
      description = "Port on bastion's tailnet address where the Circus server answers, `/nix-cache/` included; the `tofu` app hands it to `opentofu/tailscale`.";
    };
    circusRpcPort = lib.mkOption {
      type = lib.types.port;
      description = "Port on bastion's tailnet address where Circus agents reach the queue-runner; the `tofu` app hands it to `opentofu/tailscale`.";
    };
    circusAgents = lib.mkOption {
      description = "Hosts that build for Circus, each joining with its own `circus/join-token`; the `tofu` app grants them the queue-runner's port. `maxJobs` and `speedFactor` also size each builder in `nix.buildMachines` and the thinkpad's local jobs, so Circus and remote builds can each fill a host at once.";
      type = lib.types.attrsOf (
        lib.types.submodule {
          options = {
            joinTokenHash = lib.mkOption {
              type = lib.types.str;
              description = "SHA-256 of the host's `circus/join-token`, the only form the queue-runner keeps.";
            };
            maxJobs = lib.mkOption {
              type = lib.types.ints.positive;
              description = "Builds the agent runs at once.";
            };
            speedFactor = lib.mkOption {
              type = lib.types.numbers.positive;
              description = "How much the queue-runner prefers this agent over the others.";
            };
          };
        }
      );
    };
  };
  config.fleet = {
    circusPort = 3010;
    circusRpcPort = 3011;
    circusAgents = {
      bastion = {
        joinTokenHash = "1cecdab614d04103ac0d18646c22175732cd9ac1951f000207c1280c35c0c5a6";
        maxJobs = 2;
        speedFactor = 1;
      };
      beast = {
        joinTokenHash = "b994542c0901c5e60dd2e953c94e3bcbe2ec50f198ebb10613898232db30f738";
        maxJobs = 4;
        speedFactor = 2;
      };
      thinkpad = {
        joinTokenHash = "eee00ba437f918766942ac032da53ed3a3cf92b5cd0495088257d561dc64937c";
        maxJobs = 2;
        speedFactor = 1;
      };
    };
  };

  config.flake.modules.nixos.circus =
    { config, lib, ... }:
    let
      jobset = branch: {
        name = branch;
        nix_expression = "checks";
        inherit branch;
        only_build_latest = true;
      };
    in
    {
      imports = [ inputs.circus.nixosModules.circus ];
      sops = {
        secrets = {
          "circus/signing-key".restartUnits = [ "circus-queue-runner.service" ];
          "circus/github-token".restartUnits = [
            "circus-evaluator.service"
            "circus-queue-runner.service"
          ];
          "garage/circus-key-secret".restartUnits = [
            "circus-server.service"
            "circus-queue-runner.service"
          ];
        };
        templates."circus.env".restartUnits = [
          "circus-server.service"
          "circus-queue-runner.service"
        ];
        templates."circus.env".content = ''
          CIRCUS_CACHE_UPLOAD__S3__ACCESS_KEY_ID=${config.sops.placeholder."garage/circus-key-id"}
        '';
      };
      services.circus = {
        enable = true;
        server.enable = true;
        evaluator.enable = true;
        queueRunner.enable = true;
        settings = {
          server = {
            host = "0.0.0.0";
            port = circusPort;
            password_login = false;
            force_secure_cookies = true;
          };
          oauth.oidc.authelia = {
            display_name = "Authelia";
            issuer_url = "https://auth.${domain}";
            client_id = "circus";
            redirect_uri = callback;
            inherit scopes;
            groups_claim = "groups";
            allowed_groups = [ "circus-admins" ];
            role_mappings = [
              {
                group = "circus-admins";
                role = "admin";
              }
            ];
          };
          evaluator = {
            systems = [ "x86_64-linux" ];
            max_concurrent_evals = 1;
            # shortcut: Circus allows a GitHub pin only as github:OWNER/REPO, but tack fetches public pins from https://github.com/OWNER/REPO/archive/ and pins' inputs reach channel tarballs, so restricted evaluation is off; turn it back on once Circus derives those prefixes from the tack lock
            restrict_eval = false;
          };
          queue_runner = {
            local_systems = [ ];
            rpc = {
              bind = "0.0.0.0:${toString circusRpcPort}";
              allow_plaintext = true;
              join_tokens = lib.mapAttrsToList (host: agent: {
                name = "${host}-${lib.substring 0 8 agent.joinTokenHash}";
                token_hash = agent.joinTokenHash;
              }) circusAgents;
              cache_substituter = "${cache}/";
              cache_public_key = signingKey;
            };
          };
          signing = {
            enabled = true;
            key_file = config.sops.secrets."circus/signing-key".path;
            public_key = signingKey;
          };
          cache = {
            cache_url = cache;
            gc = {
              max_size_bytes = gigabytes 230;
              target_size_bytes = gigabytes 200;
            };
          };
          cache_upload = {
            enabled = true;
            store_uri = "s3://nix-cache";
            s3 = {
              region = "garage";
              endpoint_url = "http://${bastion}:${toString garagePort}";
              use_path_style = true;
              secret_access_key_file = config.sops.secrets."garage/circus-key-secret".path;
            };
          };
          logs.compress = true;
          notifications.github_token_file = config.sops.secrets."circus/github-token".path;
          declarative.projects = [
            {
              name = "infra";
              repository_url = "https://github.com/markeenmelo/infra";
              jobsets = [ (jobset "main") ];
            }
          ];
        };
      };
      systemd.services = lib.genAttrs [ "circus-server" "circus-queue-runner" ] (_: {
        after = [ "garage-bucket.service" ];
        serviceConfig.EnvironmentFile = config.sops.templates."circus.env".path;
      });
      nix.settings.narinfo-cache-negative-ttl = 0;
      fleet = {
        web.apps.ci = {
          port = circusPort;
          lanDenied = [ "path /nix-cache /nix-cache/* /prometheus" ];
        };
        oidc.clients.circus = {
          public = true;
          client_name = "Circus";
          redirect_uris = [ callback ];
          inherit scopes;
        };
      };
      services.prometheus.scrapeConfigs = [
        {
          job_name = "circus";
          metrics_path = "/prometheus";
          static_configs = [
            {
              targets = [ "127.0.0.1:${toString circusPort}" ];
              labels = {
                instance = config.networking.hostName;
                host = config.networking.hostName;
              };
            }
          ];
        }
      ];
      networking.firewall.extraInputRules = ''
        iifname "${config.services.tailscale.interfaceName}" tcp dport { ${toString circusPort}, ${toString circusRpcPort} } accept
      '';
      preservation.preserveAt."/persist".directories = [
        {
          directory = config.services.circus.settings.logs.log_dir;
          user = "circus";
          group = "circus-logs";
          mode = "2750";
        }
      ];
    };

  config.flake.modules.nixos.circus-agent =
    { config, ... }:
    let
      agent = circusAgents.${config.networking.hostName};
    in
    {
      imports = [ inputs.circus.nixosModules.circus-agent ];
      sops.secrets."circus/join-token".restartUnits = [ "circus-agent.service" ];
      services.circus-agent = {
        enable = true;
        joinTokenFile = config.sops.secrets."circus/join-token".path;
        settings.agent = {
          name = config.networking.hostName;
          runner_url = "circus://${bastion}:${toString circusRpcPort}";
          supported_features = [
            "big-parallel"
            "kvm"
            "nixos-test"
          ];
          max_jobs = agent.maxJobs;
          speed_factor = agent.speedFactor;
        };
      };
      nix.settings = {
        substituters = [ "${cache}?priority=45" ];
        trusted-public-keys = [ signingKey ];
      };
      preservation.preserveAt."/persist".directories = [
        {
          directory = "/var/lib/circus-agent";
          user = "circus-agent";
          group = "circus-agent";
          mode = "0750";
        }
      ];
    };
}
