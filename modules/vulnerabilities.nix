{
  perSystem =
    { pkgs, ... }:
    {
      apps.vulnerabilities = {
        meta.description = "vulnerabilities: scan every host's derivations against the NVD with vulnix, failing on a CVE that assets/vulnix-whitelist.toml does not list";
        program = pkgs.writeShellApplication {
          name = "vulnerabilities";
          runtimeInputs = [
            pkgs.git
            pkgs.jaq
            pkgs.vulnix
          ];
          text = ''
            cd "$(git rev-parse --show-toplevel)"
            mapfile -t drvs < <(nix eval --json .#nixosConfigurations --apply 'builtins.mapAttrs (_: host: host.config.system.build.toplevel.drvPath)' | jaq -r '.[]')
            [ "''${#drvs[@]}" -gt 0 ] || { echo "vulnerabilities: no host evaluated" >&2; exit 1; }
            vulnix --whitelist assets/vulnix-whitelist.toml "$@" "''${drvs[@]}"
          '';
        };
      };
    };
}
