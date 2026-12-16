{
  flake.modules.nixos.fan2go =
    {
      config,
      lib,
      pkgs,
      ...
    }:
    let
      yaml = pkgs.formats.yaml { };
      settings = yaml.generate "fan2go.yaml" config.fleet.fan2go;
    in
    {
      options.fleet.fan2go = lib.mkOption {
        inherit (yaml) type;
        description = "The host's fan2go sensors, curves and fans, in fan2go's YAML schema; the database path is the module's.";
      };
      config = {
        fleet.fan2go.dbPath = "/var/lib/fan2go/fan2go.db";
        systemd.services.fan2go = {
          description = "fan2go with ${config.networking.hostName}'s fan curve";
          wantedBy = [ "multi-user.target" ];
          after = [ "systemd-modules-load.service" ];
          serviceConfig = {
            ExecStart = "${lib.getExe pkgs.fan2go} -c ${settings} --no-style";
            Restart = "always";
            RestartSec = 10;
            StateDirectory = "fan2go";
          };
        };
        preservation.preserveAt."/persist".directories = [ "/var/lib/fan2go" ];
      };
    };
}
