{ config, inputs, ... }:
let
  inherit (config.fleet) hosts garagePort;
  serverPort = 3010;
  rpcPort = 3011;
  # public half of circus/signing-key in secrets/hosts/bastion.yaml
  signingKey = "bastion-circus-1:J0WoRIcxZBBaTQ8QVcD5+QMpZYQ+qy0c30ouNlglQHY=";
  # SHA-256 of circus/join-token in secrets/hosts/bastion.yaml
  joinTokenHash = "1cecdab614d04103ac0d18646c22175732cd9ac1951f000207c1280c35c0c5a6";
  gigabytes = n: n * 1000 * 1000 * 1000;
in
{
  flake.modules.nixos.circus =
    { config, lib, ... }:
    let
      garage = "http://${hosts.bastion.tailnetAddress}:${toString garagePort}";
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
            host = "127.0.0.1";
            port = serverPort;
            password_login = false;
          };
          evaluator = {
            systems = [ "x86_64-linux" ];
            max_concurrent_evals = 1;
          };
          queue_runner = {
            local_systems = [ ];
            rpc = {
              bind = "127.0.0.1:${toString rpcPort}";
              allow_plaintext = true;
              join_tokens = [
                {
                  name = "bastion";
                  token_hash = joinTokenHash;
                }
              ];
              cache_substituter = "http://127.0.0.1:${toString serverPort}/nix-cache/";
              cache_public_key = signingKey;
            };
          };
          signing = {
            enabled = true;
            key_file = config.sops.secrets."circus/signing-key".path;
            public_key = signingKey;
          };
          cache.gc = {
            max_size_bytes = gigabytes 230;
            target_size_bytes = gigabytes 200;
          };
          cache_upload = {
            enabled = true;
            store_uri = "s3://nix-cache";
            s3 = {
              region = "garage";
              endpoint_url = garage;
              use_path_style = true;
              secret_access_key_file = config.sops.secrets."garage/circus-key-secret".path;
            };
          };
          logs.compress = true;
          declarative.projects = [
            {
              name = "infra";
              repository_url = "https://github.com/markeenmelo/infra";
              jobsets = map jobset [
                "dev"
                "main"
              ];
            }
          ];
        };
      };
      systemd.services = lib.genAttrs [ "circus-server" "circus-queue-runner" ] (_: {
        after = [ "garage-bucket.service" ];
        serviceConfig.EnvironmentFile = config.sops.templates."circus.env".path;
      });
      preservation.preserveAt."/persist".directories = [
        {
          directory = "/var/lib/circus";
          user = "circus";
          group = "circus";
          mode = "0711";
        }
      ];
    };

  flake.modules.nixos.circus-agent =
    { config, ... }:
    {
      imports = [ inputs.circus.nixosModules.circus-agent ];
      sops.secrets."circus/join-token".restartUnits = [ "circus-agent.service" ];
      services.circus-agent = {
        enable = true;
        joinTokenFile = config.sops.secrets."circus/join-token".path;
        settings.agent = {
          name = config.networking.hostName;
          runner_url = "circus://127.0.0.1:${toString rpcPort}";
          supported_features = [
            "big-parallel"
            "kvm"
            "nixos-test"
          ];
          max_jobs = 2;
        };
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
