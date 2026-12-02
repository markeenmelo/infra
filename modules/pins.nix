_: {
  perSystem =
    {
      config,
      lib,
      pkgs,
      ...
    }:
    let
      pins = {
        caddy = [ "--version=skip" ];
      };
      inherit (pkgs) nix-update;
      nixUpdate =
        name: flags:
        "GITHUB_TOKEN=\"$github_token\" "
        + lib.escapeShellArgs (
          [
            "nix-update"
            "--flake"
            "--override-filename"
            "pkgs/${name}.nix"
          ]
          ++ flags
          ++ [ "legacyPackages.${pkgs.stdenv.hostPlatform.system}.${name}" ]
        );
    in
    {
      legacyPackages = lib.mapAttrs (name: _: pkgs.callPackage ../pkgs/${name}.nix { }) pins;
      packages.tack = pkgs.tack;
      checks.tack-resolver = pkgs.runCommand "tack-resolver" { } ''
        cmp ${pkgs.tack.src}/.tack/default.nix ${../.tack/default.nix} || {
          echo ".tack/default.nix differs from the resolver of nixpkgs' tack: run tack init --resolver" >&2
          exit 1
        }
        touch $out
      '';
      apps.update = {
        meta.description = "update: move every tack pin, then run update-pins and trust, each in a fresh evaluation that reads the moved pins";
        program = pkgs.writeShellApplication {
          name = "update";
          runtimeInputs = [ pkgs.git ];
          text = ''
            cd "$(git rev-parse --show-toplevel)"
            nix run .#tack -- update
            nix run .#update-pins
            nix run .#trust
          '';
        };
      };
      apps.update-pins = {
        meta.description = "update-pins: bump each pkgs/NAME.nix in pins, every Caddy plugin, Grafana dashboard, the CrowdSec hub commit, tack's resolver, the GitHub Actions and the OpenTofu providers to the latest upstream, with their hashes";
        program = pkgs.writeShellApplication {
          name = "update-pins";
          excludeShellChecks = [ "SC2016" ];
          runtimeInputs = [
            pkgs.curl
            pkgs.git
            pkgs.gh
            pkgs.gnugrep
            pkgs.gnused
            pkgs.jaq
            pkgs.opentofu
            pkgs.pinact
            nix-update
            config.packages.tack
          ];
          text = lib.concatLines (
            [ (builtins.readFile ../assets/update-pins.sh) ]
            ++ lib.mapAttrsToList nixUpdate pins
            ++ [ "update_providers" ]
          );
        };
      };
    };
}
