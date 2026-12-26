{ inputs, ... }:
{
  flake.modules.nixos.dorian =
    {
      config,
      lib,
      pkgs,
      ...
    }:
    {
      sops = {
        secrets.dorian-token.key = "dorian/token";
        templates."dorian.env" = {
          content = "DORIAN_TOKEN='${config.sops.placeholder.dorian-token}'";
          restartUnits = [ "dorian.service" ];
        };
      };

      systemd.services.dorian = {
        description = "Dorian Call of Cthulhu Discord dice roller";
        after = [ "network-online.target" ];
        wants = [ "network-online.target" ];
        wantedBy = [ "multi-user.target" ];
        serviceConfig = lib.mergeAttrsList [
          (import ./_sandboxed-service.nix)
          {
            DynamicUser = true;
            EnvironmentFile = config.sops.templates."dorian.env".path;
            ExecStart = lib.getExe (
              pkgs.callPackage ../../pkgs/dorian.nix {
                src = inputs.dorian;
                py-cord-src = inputs.py-cord;
                py-cord-version = (lib.importJSON ../../.tack/pins.lock.json).py-cord.version;
              }
            );
            Restart = "always";
            RestartSec = 5;
          }
        ];
      };
    };
}
