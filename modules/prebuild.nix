{ config, lib, ... }:
let
  repository = "git.${config.fleet.domain}/marcos/infra";
  targets = lib.attrNames (
    lib.filterAttrs (_: host: host.system == config.fleet.hosts.bastion.system) config.fleet.hosts
  );
in
{
  flake.modules.nixos.prebuild =
    { config, pkgs, ... }:
    {
      nix.settings.allowed-users = [ "prebuild" ];
      systemd.services.prebuild = {
        description = "Build every host of the main branch, so its builds are in the binary cache before a deploy";
        startAt = "*:0/10";
        after = [
          "network-online.target"
          "forgejo.service"
          "caddy.service"
        ];
        wants = [ "network-online.target" ];
        path = [
          config.nix.package
          pkgs.git
          pkgs.jaq
          config.services.niks3.package
        ];
        environment.XDG_CACHE_HOME = "%C/prebuild";
        enableStrictShellChecks = true;
        serviceConfig = {
          Type = "oneshot";
          DynamicUser = true;
          User = "prebuild";
          StateDirectory = "prebuild";
          CacheDirectory = "prebuild";
          RuntimeDirectory = "prebuild";
          LoadCredential = "upload-token:${config.services.niks3-auto-upload.authTokenFile}";
          Nice = 10;
          IOSchedulingClass = "idle";
          TimeoutStartSec = "6h";
          ExecStopPost = pkgs.writeShellScript "prebuild-timed-out" ''
            if [ "$SERVICE_RESULT" = timeout ] && [ -f "$STATE_DIRECTORY/building" ]; then
              mv "$STATE_DIRECTORY/building" "$STATE_DIRECTORY/failed"
              touch "$STATE_DIRECTORY/failed"
            fi
          '';
        };
        script = ''
          set -o pipefail
          rev=$(git ls-remote https://${repository} refs/heads/main | cut -f1)
          [[ $rev =~ ^[0-9a-f]{40}$ ]]
          marker=$STATE_DIRECTORY/published
          if [[ -f $marker && $(cat "$marker") == "$rev" && -n $(find "$marker" -mtime -7 -print) ]]; then
            exit 0
          fi
          failed=$STATE_DIRECTORY/failed
          if [[ -f $failed && $(cat "$failed") == "$rev" && -n $(find "$failed" -mtime -1 -print) ]]; then
            echo "prebuild: $rev failed within the last day; retrying once a day or when main moves" >&2
            exit 1
          fi
          trap 'echo "$rev" > "$failed"' ERR
          echo "$rev" > "$STATE_DIRECTORY/building"
          paths=$RUNTIME_DIRECTORY/paths
          nix build --out-link "$RUNTIME_DIRECTORY/toplevel" --print-out-paths --keep-going --print-build-logs ${
            lib.concatMapStringsSep " " (
              host:
              "\"git+https://${repository}?rev=$rev#nixosConfigurations.${host}.config.system.build.toplevel\""
            ) targets
          } > "$paths"
          niks3 push --server-url ${lib.escapeShellArg config.services.niks3.cacheUrl} \
            --auth-token-path "$CREDENTIALS_DIRECTORY/upload-token" --stdin < "$paths" > "$RUNTIME_DIRECTORY/receipts"
          jaq -se --rawfile paths "$paths" -f ${pkgs.writeText "receipts.jq" ''
            ($paths | split("\n") | map(select(length > 0)) | unique) as $want |
            ($want != []) and (map(.path) | unique == $want) and
            all(.[]; .status == "ok" and (.skipped == null) and (.other_build == null))
          ''} "$RUNTIME_DIRECTORY/receipts" > /dev/null
          echo "$rev" > "$marker"
        '';
      };
      preservation.preserveAt."/persist".directories = [
        {
          directory = "/var/lib/private/prebuild";
          configureParent = true;
          parent.mode = "0700";
        }
      ];
    };
}
