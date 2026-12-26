{ inputs, self, ... }:
{
  perSystem =
    {
      config,
      lib,
      pkgs,
      ...
    }:
    {
      legacyPackages.caddy = pkgs.callPackage ../../pkgs/caddy.nix { };
      legacyPackages.invidious-companion = pkgs.callPackage ../../pkgs/invidious-companion.nix {
        src = inputs.invidious-companion;
      };
      legacyPackages.jobops = pkgs.callPackage ../../pkgs/jobops.nix {
        src = inputs.job-ops;
        camoufox = pkgs.callPackage ../../pkgs/camoufox.nix { src = inputs.camoufox; };
      };
      legacyPackages.minuspod-ui =
        (pkgs.callPackage ../../pkgs/minuspod.nix {
          src = inputs.minuspod;
          onnx-asr-src = inputs.onnx-asr;
        }).ui;
      packages.tack = pkgs.tack;
      legacyPackages.pinSources =
        lib.mapAttrsToList (_: input: "${input}") (
          lib.filterAttrs (
            name: input: !lib.hasPrefix "_" name && (lib.isString input || input ? outPath)
          ) inputs
        )
        ++ [ "${self}" ];
      checks.tack-resolver = pkgs.runCommand "tack-resolver" { } ''
        cmp ${pkgs.tack.src}/.tack/default.nix ${../../.tack/default.nix} || {
          echo ".tack/default.nix differs from the resolver of nixpkgs' tack: run tack init --resolver" >&2
          exit 1
        }
        touch $out
      '';
      apps.update = {
        meta.description = "update: move every tack pin, then run update-pins in a fresh evaluation that reads the moved pins";
        program = pkgs.writeShellApplication {
          name = "update";
          runtimeInputs = [ pkgs.git ];
          text = ''
            cd "$(git rev-parse --show-toplevel)"
            nix run .#tack -- update
            nix run .#update-pins
          '';
        };
      };
      apps.update-pins = {
        meta.description = "update-pins: bump Caddy and every plugin, the dependency hashes of invidious-companion, JobOps and MinusPod's web UI, tack's resolver and the OpenTofu providers to the latest upstream, with their hashes";
        program = pkgs.writeShellApplication {
          name = "update-pins";
          excludeShellChecks = [ "SC2016" ];
          runtimeInputs = [
            pkgs.curl
            pkgs.git
            pkgs.gh
            pkgs.gnugrep
            pkgs.gnused
            pkgs.coreutils
            pkgs.jaq
            pkgs.opentofu
            pkgs.nix-update
            config.packages.tack
          ];
          text = ''
            ${builtins.readFile ../../assets/update-pins.sh}
            caddy_failed=0
            update_caddy ${lib.escapeShellArg "legacyPackages.${pkgs.stdenv.hostPlatform.system}.caddy"} || caddy_failed=1
            dependencies_failed=0
            update_dependencies pkgs/invidious-companion.nix ${lib.escapeShellArg "legacyPackages.${pkgs.stdenv.hostPlatform.system}.invidious-companion"} || dependencies_failed=1
            update_dependencies pkgs/jobops.nix ${lib.escapeShellArg "legacyPackages.${pkgs.stdenv.hostPlatform.system}.jobops"} || dependencies_failed=1
            update_dependencies pkgs/minuspod.nix ${lib.escapeShellArg "legacyPackages.${pkgs.stdenv.hostPlatform.system}.minuspod-ui"} || dependencies_failed=1
            update_providers && [ "$caddy_failed" = 0 ] && [ "$dependencies_failed" = 0 ]
          '';
        };
      };
    };
}
