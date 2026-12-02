{ config, lib, ... }:
let
  trust = import ./_trust.nix config.flake.nixosConfigurations;
in
{
  perSystem =
    { config, pkgs, ... }:
    {
      checks.trust = pkgs.runCommand "trust" { } (
        lib.throwIf (lib.importJSON ../assets/trust.json != trust.hashed)
          "assets/trust.json no longer matches what the hosts evaluate to: run `nix run .#trust`, read the diff and commit it"
          "touch $out"
      );
      apps.trust = {
        meta.description = "trust: rewrite assets/trust.json from what every host evaluates to";
        program = pkgs.writeShellApplication {
          name = "trust";
          runtimeInputs = [
            pkgs.git
            config.formatter
          ];
          text = ''
            cd "$(git rev-parse --show-toplevel)"
            install -m 644 ${pkgs.writeText "trust.json" (builtins.toJSON trust.hashed)} assets/trust.json
            treefmt assets/trust.json
          '';
        };
      };
    };
}
