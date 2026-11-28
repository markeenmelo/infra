{ inputs, ... }:
{
  flake.modules.nixos.ncro =
    {
      config,
      lib,
      pkgs,
      ...
    }:
    let
      port = 19380;
      upstream =
        url:
        let
          parts = lib.splitString "?priority=" url;
        in
        {
          url = lib.removeSuffix "/" (lib.head parts);
          priority = if lib.length parts > 1 then lib.toInt (lib.last parts) else 40;
        };
    in
    {
      imports = [ inputs.ncro.nixosModules.default ];
      services.ncro = {
        enable = true;
        package = inputs.ncro.packages.${pkgs.stdenv.hostPlatform.system}.default;
        inherit port;
        addUpstreamPublicKeys = false;
        settings = {
          server.listen = "127.0.0.1:${toString port}";
          upstreams = map upstream config.nix.settings.substituters;
          cache.negative_ttl = "1m";
          mesh.enabled = false;
        };
      };
      fleet.loopbackGuards.ncro = {
        ports = [ port ];
        users = [ "root" ];
      };
    };
}
