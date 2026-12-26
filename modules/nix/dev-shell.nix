{
  perSystem =
    {
      config,
      lib,
      pkgs,
      ...
    }:
    {
      formatter = pkgs.nixfmt-tree.override {
        runtimeInputs = [
          pkgs.actionlint
          pkgs.biome
          pkgs.opentofu
          pkgs.shellcheck
          pkgs.shfmt
          pkgs.stylua
          pkgs.taplo
          pkgs.zizmor
        ];
        settings = {
          excludes = [
            "secrets/*"
          ];
          formatter = {
            tofu = {
              command = "tofu";
              options = [ "fmt" ];
              includes = [ "*.tf" ];
            };
            stylua = {
              command = "stylua";
              includes = [
                "*.lua"
                "*.luau"
              ];
            };
            shfmt = {
              command = "shfmt";
              options = [
                "-w"
                "-i=2"
                "-sr"
              ];
              includes = [ "*.sh" ];
            };
            taplo = {
              command = "taplo";
              options = [ "format" ];
              includes = [ "*.toml" ];
            };
            actionlint = {
              command = "actionlint";
              options = [
                "-config-file"
                ".forgejo/actionlint.yaml"
              ];
              includes = [ ".forgejo/workflows/*.yml" ];
            };
            zizmor = {
              command = "zizmor";
              options = [
                "--offline"
                "--quiet"
                "--config"
                ".forgejo/zizmor.yml"
              ];
              includes = [ ".forgejo/workflows/*.yml" ];
            };
            biome = {
              command = "biome";
              options = [
                "format"
                "--write"
                "--indent-style=space"
              ];
              includes = [
                "*.json"
                "*.yaml"
                "*.yml"
              ];
            };
          };
        };
      };
      devShells.default = pkgs.mkShellNoCC {
        packages = [
          config.formatter
          pkgs.jaq
          pkgs.mkpasswd
          pkgs.openssl
          pkgs.sops
        ];
      };
      checks = {
        dev-shell = config.devShells.default;
        apps = pkgs.runCommand "apps" {
          programs = lib.mapAttrsToList (_: app: app.program) config.apps;
        } "touch $out";
        format =
          pkgs.runCommand "format"
            {
              nativeBuildInputs = [
                config.formatter
              ];
            }
            ''
              cp -r ${../../.} tree
              chmod -R u+w tree
              cd tree
              treefmt --ci --walk filesystem --tree-root .
              touch $out
            '';
        links = pkgs.runCommand "links" { } ''
          cd ${../../.}
          set -f
          status=0
          slugs() { awk '/^```/ { fence = !fence } !fence' "$1" | grep -E '^#{1,6} ' | sed -E 's/^#+ +//; s/[`*]//g' | tr '[:upper:]' '[:lower:]' | sed -E 's/[^a-z0-9 _-]//g; s/ /-/g'; }
          while IFS= read -r -d "" f; do
            for l in $(grep -oE '\]\([^)[:space:]]+' "$f" | cut -c3- | grep -vE '^[a-z]+:'); do
              path=''${l%%#*}
              target=$f
              if [ -n "$path" ]; then
                target=$(dirname "$f")/$path
                [ -e "$target" ] || { echo "$f: broken link $l" >&2; status=1; continue; }
              fi
              case $l in
                *#*) case $target in
                  *.md) grep -qxF -- "''${l#*#}" <<< "$(slugs "$target")" || { echo "$f: broken anchor $l" >&2; status=1; } ;;
                esac ;;
              esac
            done
          done < <(find . -name '*.md' -print0)
          [ "$status" -eq 0 ]
          touch $out
        '';
      };
    };
}
