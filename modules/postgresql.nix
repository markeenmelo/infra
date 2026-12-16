{
  flake.modules.nixos.postgresql =
    {
      config,
      lib,
      pkgs,
      ...
    }:
    {
      key = "fleet-postgresql";
      services.postgresql = {
        enable = true;
        package = lib.mkForce pkgs.postgresql_17;
        dataDir = "/srv/postgresql/${config.services.postgresql.package.psqlSchema}";
      };
      systemd.services.postgresql.unitConfig = {
        AssertPathExists = "${config.services.postgresql.dataDir}/PG_VERSION";
        RequiresMountsFor = config.services.postgresql.dataDir;
      };
    };
}
