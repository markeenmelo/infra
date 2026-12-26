{
  config,
  inputs,
  lib,
  ...
}:
let
  inherit (config.fleet) hosts garagePort nixCachePort;
  inherit (config.flake.modules.nixos) postgresql;
  bastion = hosts.bastion.tailnetAddress;
  url = "http://${bastion}:${toString nixCachePort}";
  # public half of niks3/sign-key in secrets/hosts/bastion.yaml
  signingKey = "bastion-niks3-1:i4x8nkMe5DZqMqUN1zEypxLNLZ2TjYAdH2XOVExSp3s=";
in
{
  options.fleet.nixCachePort = lib.mkOption {
    type = lib.types.port;
    description = "Port on bastion's tailnet address where niks3 serves the fleet's binary cache and takes the builder's uploads; the `tofu` app hands it to `opentofu/tailscale` as `fleet.ports.nix_cache`.";
  };
  config.fleet.nixCachePort = 5751;

  config.flake.modules.nixos.niks3 =
    {
      config,
      lib,
      pkgs,
      ...
    }:
    let
      credentials = "/run/niks3-credentials";
      secret = name: "${credentials}/${name}";
      sources = {
        api-token = "niks3/api-token";
        sign-key = "niks3/sign-key";
        s3-key-id = "garage/niks3-key-id";
        s3-key-secret = "garage/niks3-key-secret";
      };
      loaded = {
        LoadCredential = lib.mapAttrsToList (
          name: source: "${name}:${config.sops.secrets.${source}.path}"
        ) sources;
        BindReadOnlyPaths = [ "%d:${credentials}" ];
      };
    in
    {
      imports = [
        postgresql
        "${inputs.niks3}/nix/nixosModules/niks3.nix"
      ];
      sops.secrets = lib.genAttrs (lib.attrValues sources) (_: {
        restartUnits = [ "niks3.service" ];
      });
      services.niks3 = {
        enable = true;
        package = pkgs.niks3;
        serverPackage = pkgs.niks3;
        httpAddr = "0.0.0.0:${toString nixCachePort}";
        cacheUrl = url;
        apiTokenFile = secret "api-token";
        signKeyFiles = [ (secret "sign-key") ];
        s3 = {
          endpoint = "${bastion}:${toString garagePort}";
          bucket = "nix-cache";
          region = "garage";
          useSSL = false;
          bucketLookup = "path";
          accessKeyFile = secret "s3-key-id";
          secretKeyFile = secret "s3-key-secret";
        };
        readProxy = {
          enable = true;
          redirectTTL = "15m";
        };
        gc.olderThan = "120h";
      };
      systemd.services = {
        niks3 = {
          after = [ "garage-bucket.service" ];
          requires = [ "garage-bucket.service" ];
          serviceConfig = loaded;
        };
        niks3-gc.serviceConfig = loaded;
      };
      networking.firewall.extraInputRules = ''
        iifname "${config.services.tailscale.interfaceName}" tcp dport ${toString nixCachePort} accept
      '';
    };

  config.flake.modules.nixos.niks3-cache = {
    key = "fleet-niks3-cache";
    nix.settings = {
      substituters = [ "${url}?priority=30" ];
      trusted-public-keys = [ signingKey ];
    };
  };

  config.flake.modules.nixos.niks3-upload =
    { config, ... }:
    {
      imports = [ "${inputs.niks3}/nix/nixosModules/niks3-auto-upload.nix" ];
      sops.secrets."niks3/api-token".restartUnits = [ "niks3-auto-upload.service" ];
      nix.settings.allowed-users = [ "niks3-auto-upload" ];
      preservation.preserveAt."/persist".directories = [
        (import ../hosts/_private-state.nix "niks3-hook")
      ];
      fleet.alerts."Cache uploads failing" = {
        datasource = "loki";
        expr = "sum(count_over_time({host=\"${config.networking.hostName}\", unit=\"niks3-auto-upload.service\"} |~ `Upload failed|Failed to queue|Failed to requeue|no longer exists` [20m]))";
        for = "50m";
        summary = "niks3 has kept failing to upload build outputs to the binary cache for over half an hour; `journalctl -u niks3-auto-upload` gives the reason, such as the Garage bucket at its quota";
      };
      services.niks3-auto-upload = {
        enable = true;
        serverUrl = url;
        authTokenFile = config.sops.secrets."niks3/api-token".path;
        verifyS3Integrity = true;
      };
    };
}
