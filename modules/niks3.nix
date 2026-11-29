{
  config,
  inputs,
  lib,
  ...
}:
let
  inherit (config.fleet) hosts garagePort nixCachePort;
  bastion = hosts.bastion.tailnetAddress;
in
{
  options.fleet.nixCachePort = lib.mkOption {
    type = lib.types.port;
    description = "Port on bastion's tailnet address where niks3 serves the fleet's binary cache and takes the builders' uploads.";
  };
  config.fleet.nixCachePort = 5751;

  config.flake.modules.nixos.niks3 =
    { config, pkgs, ... }:
    let
      secret = name: config.sops.secrets."niks3/${name}".path;
      owned = {
        owner = config.services.niks3.user;
        restartUnits = [ "niks3.service" ];
      };
    in
    {
      imports = [ "${inputs.niks3}/nix/nixosModules/niks3.nix" ];
      sops.secrets = {
        "niks3/api-token" = owned;
        "niks3/sign-key" = owned;
        "niks3/s3-key-id" = owned // {
          key = "garage/circus-key-id";
        };
        "niks3/s3-key-secret" = owned // {
          key = "garage/circus-key-secret";
        };
      };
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
      systemd.services.niks3.after = [ "garage-bucket.service" ];
      networking.firewall.extraInputRules = ''
        iifname "${config.services.tailscale.interfaceName}" tcp dport ${toString nixCachePort} accept
      '';
    };
}
