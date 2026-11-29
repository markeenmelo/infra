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
in
{
  options.fleet.nixCachePort = lib.mkOption {
    type = lib.types.port;
    description = "Port on bastion's tailnet address where niks3 serves the fleet's binary cache and takes the builders' uploads.";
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
        s3-key-id = "garage/circus-key-id";
        s3-key-secret = "garage/circus-key-secret";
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
        cacheUrl = "http://${bastion}:${toString nixCachePort}";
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
}
