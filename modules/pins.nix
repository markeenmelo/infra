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
            "modules/${name}.pkg.nix"
          ]
          ++ flags
          ++ [ "legacyPackages.${pkgs.stdenv.hostPlatform.system}.${name}" ]
        );
    in
    {
      legacyPackages = lib.mapAttrs (name: _: pkgs.callPackage ./${name}.pkg.nix { }) pins;
      packages.tack = pkgs.tack;
      checks.tack-resolver = pkgs.runCommand "tack-resolver" { } ''
        cmp ${pkgs.tack.src}/.tack/default.nix ${../.tack/default.nix} || {
          echo ".tack/default.nix differs from the resolver of nixpkgs' tack: run tack init --resolver" >&2
          exit 1
        }
        touch $out
      '';
      apps.update = {
        meta.description = "update: move every tack pin, then bump each NAME.pkg.nix in pins, every Caddy plugin, Grafana dashboard, the CrowdSec hub commit, tack's resolver, the GitHub Actions and the OpenTofu providers to the latest upstream, with their hashes, and rewrite the trust snapshot";
        program = pkgs.writeShellApplication {
          name = "update";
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
            [
              ''cd "$(git rev-parse --show-toplevel)"''
              "tack update"
              (builtins.readFile ./update-pins.sh)
            ]
            ++ lib.mapAttrsToList nixUpdate pins
            ++ [
              "update_providers"
              "nix run .#trust"
            ]
          );
        };
      };
    };
}
