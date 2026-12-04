{ inputs, ... }:
{
  imports = [ inputs.git-hooks.flakeModule ];

  perSystem =
    {
      config,
      lib,
      pkgs,
      ...
    }:
    {
      pre-commit.settings = {
        excludes = [ "^secrets/" ];
        hooks = {
          treefmt = {
            enable = true;
            package = config.formatter;
          };
          deadnix = {
            enable = true;
            settings.exclude = [ ".tack/default.nix" ];
          };
          statix = {
            enable = true;
            settings = {
              ignore = [ ".tack/*" ];
              config = "${(pkgs.formats.toml { }).generate "statix.toml" { disabled = [ "repeated_keys" ]; }}";
            };
          };
          check-merge-conflicts.enable = true;
          check-added-large-files.enable = true;
          check-case-conflicts.enable = true;
          check-symlinks.enable = true;
          check-executables-have-shebangs.enable = true;
          check-shebang-scripts-are-executable.enable = true;
          detect-private-keys.enable = true;
          ripsecrets = {
            enable = true;
            excludes = [ "^assets/trust\\.json$" ];
          };
          trim-trailing-whitespace.enable = true;
          end-of-file-fixer.enable = true;
          check-json.enable = true;
          check-toml.enable = true;
          check-yaml.enable = true;
          no-commit-to-branch = {
            enable = true;
            settings.branch = [
              "dev"
              "main"
            ];
          };
          commitizen.enable = true;
          tflint.enable = true;
          action-validator = {
            enable = true;
            files = "^\\.forgejo/workflows/";
          };
          check-vcs-permalinks.enable = true;
          nil.enable = true;
          nixf-diagnose = {
            enable = true;
            excludes = [ "^\\.tack/default\\.nix$" ];
          };
          rumdl = {
            enable = true;
            settings.configuration = {
              MD013.enabled = false;
              MD041.enabled = false;
            };
          };
        };
      };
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
        dispatch = pkgs.writeScript "prek-dispatch" ''
          #!/bin/sh
          hook="$(git rev-parse --absolute-git-dir)/prek-hooks/''${0##*/}"
          [ -x "$hook" ] || exit 0
          exec "$hook" "$@"
        '';
        packages = [
          config.formatter
          pkgs.jaq
          pkgs.mkpasswd
          pkgs.openssl
          pkgs.sops
        ]
        ++ config.pre-commit.settings.enabledPackages;
        shellHook = ''
          # 01774bf7…: this repository's root commit
          if git cat-file -e '01774bf7b9a300bf5e8e739c2da8fc2f44d2de13^{commit}' 2> /dev/null &&
            [ "$(git config --local --get core.bare)" != true ] && ! git config --local --get core.worktree > /dev/null; then
            common=$(git rev-parse --path-format=absolute --git-common-dir)
            hooks=$(git rev-parse --absolute-git-dir)/prek-hooks
            link=$(git rev-parse --show-toplevel)/.pre-commit-config.yaml
            [ -e "$hooks/pre-commit" ] || { [ ! -L "$link" ] || rm "$link"; }
            git config extensions.worktreeConfig true
            (
              trap 'git config --worktree --unset-all core.hooksPath' EXIT
              git config --worktree core.hooksPath "$hooks"
              ${config.pre-commit.installationScript}
            )
            mkdir -p "$common/prek-dispatch"
            for h in "$hooks"/*; do
              [ ! -e "$h" ] || install -m 0755 "$dispatch" "$common/prek-dispatch/''${h##*/}"
            done
            git config --local core.hooksPath "$common/prek-dispatch"
            nix-store --add-root "$(git rev-parse --absolute-git-dir)/prek" --realise ${config.pre-commit.settings.package} > /dev/null
            grep -qxF /.pre-commit-config.yaml "$common/info/exclude" 2> /dev/null ||
              echo /.pre-commit-config.yaml >> "$common/info/exclude"
          fi
        '';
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
              cp -r ${../.} tree
              chmod -R u+w tree
              cd tree
              treefmt --ci --walk filesystem --tree-root .
              touch $out
            '';
        links = pkgs.runCommand "links" { } ''
          cd ${../.}
          set -f
          status=0
          while IFS= read -r -d "" f; do
            for l in $(grep -oE '\]\([^)#[:space:]]+' "$f" | cut -c3- | grep -vE '^[a-z]+:'); do
              [ -e "$(dirname "$f")/$l" ] || { echo "$f: broken link $l" >&2; status=1; }
            done
          done < <(find . -name '*.md' -print0)
          [ "$status" -eq 0 ]
          touch $out
        '';
      };
    };
}
