{ config, lib, ... }:
let
  repository = "github.com/markeenmelo/infra";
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
        after = [ "network-online.target" ];
        wants = [ "network-online.target" ];
        path = [
          config.nix.package
          pkgs.git
        ];
        environment.XDG_CACHE_HOME = "%C/prebuild";
        enableStrictShellChecks = true;
        serviceConfig = {
          Type = "oneshot";
          DynamicUser = true;
          User = "prebuild";
          StateDirectory = "prebuild";
          CacheDirectory = "prebuild";
          Nice = 10;
          IOSchedulingClass = "idle";
          TimeoutStartSec = "6h";
        };
        script = ''
          rev=$(git ls-remote https://${repository} refs/heads/main | cut -f1)
          [[ $rev =~ ^[0-9a-f]{40}$ ]]
          [ "$rev" != "$(cat "$STATE_DIRECTORY/built" 2> /dev/null)" ] || exit 0
          nix build --no-link --keep-going --print-build-logs ${
            lib.concatMapStringsSep " " (
              host:
              "\"github:${lib.removePrefix "github.com/" repository}/$rev#nixosConfigurations.${host}.config.system.build.toplevel\""
            ) targets
          }
          echo "$rev" > "$STATE_DIRECTORY/built"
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
