{
  config,
  lib,
  inputs,
  ...
}:
let
  inherit (config.fleet) hosts;
  systems = lib.unique (lib.mapAttrsToList (_: host: host.system) hosts);
  nodes = config.flake.deploy.nodes;
  deployLib =
    pkgs:
    (pkgs.appendOverlays [
      inputs.deploy-rs.overlays.default
      (_: prev: {
        deploy-rs = {
          inherit (pkgs) deploy-rs;
          inherit (prev.deploy-rs) lib;
        };
      })
    ]).deploy-rs.lib;
  sudo = {
    security.sudo-rs = {
      enable = true;
      extraRules = [
        {
          users = [ "deploy" ];
          runAs = "root";
          commands =
            map
              (command: {
                inherit command;
                options = [ "NOPASSWD" ];
              })
              [
                "/nix/store/*/activate-rs *"
                "/run/current-system/sw/bin/rm *"
                "/run/current-system/sw/bin/systemctl reboot"
                "/run/current-system/sw/bin/systemctl poweroff"
              ];
        }
      ];
    };
  };
in
{
  flake = {
    deploy.nodes = lib.mapAttrs (name: host: {
      hostname = name;
      sshUser = "deploy";
      remoteBuild =
        let
          inherit (config.flake.nixosConfigurations.${name}.config) nix;
        in
        nix.settings.max-jobs != 0 || nix.distributedBuilds;
      groups = [ (if host.alwaysOn then "servers" else "workstations") ];
      profiles.system = {
        user = "root";
        path =
          let
            nixos = config.flake.nixosConfigurations.${name};
          in
          (deployLib nixos.pkgs).activate.nixos nixos;
      };
    }) hosts;

    checks = lib.mkMerge [
      (lib.genAttrs systems (
        system:
        lib.concatMapAttrs (
          name: node:
          lib.mapAttrs' (check: lib.nameValuePair "${check}-${name}") (
            (deployLib inputs.nixpkgs.legacyPackages.${system}).deployChecks { nodes.${name} = node; }
          )
        ) (lib.filterAttrs (name: _: config.fleet.hosts.${name}.system == system) config.flake.deploy.nodes)
      ))
      {
        ${config.fleet.hosts.bastion.system}.deploy-sudo =
          let
            pkgs = inputs.nixpkgs.legacyPackages.${config.fleet.hosts.bastion.system};
            activate = pkgs.runCommand "probe" { } ''
              mkdir $out
              ln -s ${pkgs.writeShellScript "activate" "id -u"} $out/activate-rs
            '';
          in
          pkgs.testers.runNixOSTest {
            name = "deploy-sudo";
            nodes.machine = {
              imports = [ sudo ];
              users = {
                users.deploy = {
                  isSystemUser = true;
                  group = "deploy";
                  extraGroups = [ "wheel" ];
                };
                groups.deploy = { };
              };
              system.extraDependencies = [ activate ];
              security.sudo-rs.execWheelOnly = true;
            };
            testScript = ''
              from datetime import timedelta

              def deploy(command):
                  return f"runuser -u deploy -- sudo -n -u root {command}"

              machine.wait_for_unit("multi-user.target")
              canary = "/tmp/deploy-rs-canary-" + "a1" * 16
              machine.succeed(f"touch {canary}")
              machine.succeed(deploy(f"rm {canary}"))
              machine.fail(f"test -e {canary}")
              assert machine.succeed(deploy("${activate}/activate-rs activate x")).strip() == "0"
              machine.fail(deploy("/run/current-system/sw/bin/systemctl status"))
              machine.fail(deploy("/run/current-system/sw/bin/systemctl reboot now"))
              machine.fail(deploy("/run/current-system/sw/bin/systemctl poweroff --no-wall"))
              machine.fail(deploy("id"))
              machine.execute(deploy("/run/current-system/sw/bin/systemctl reboot"), check_return=False, check_output=False)
              machine.wait_for_shutdown(timeout=timedelta(minutes=2))
              machine.start()
              machine.wait_for_unit("multi-user.target")
              machine.execute(deploy("/run/current-system/sw/bin/systemctl poweroff"), check_return=False, check_output=False)
              machine.wait_for_shutdown(timeout=timedelta(minutes=2))
            '';
          };
      }
    ];

    modules.nixos.base =
      { pkgs, ... }:
      {
        imports = [ sudo ];
        users = {
          users.deploy = {
            isSystemUser = true;
            group = "deploy";
            useDefaultShell = true;
            openssh.authorizedKeys.keys = [
              "restrict ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIGT8qIye6ycv8MsJFQuX05FGRhyhouGszp2SW7Qmbz0D"
            ];
          };
          groups.deploy = { };
        };
        system.activationScripts.diff = {
          supportsDryActivation = true;
          text = ''
            [ -e /run/current-system ] && ${lib.getExe pkgs.dix} diff /run/current-system "$systemConfig" || true
          '';
        };
        services.openssh.settings.AllowUsers = [ "deploy" ];
        nix.settings.trusted-users = [ "deploy" ];
      };
  };

  perSystem =
    {
      lib,
      pkgs,
      ...
    }:
    let
      hostCases = lib.concatMapStrings (name: "  ${name}) ;;\n") (lib.attrNames hosts);
      deployCases = lib.concatMapStrings (
        name: "  ${name}) exec \"$deploy\" --no-demarcate-output \".#${name}\" \"$@\" -- --quiet ;;\n"
      ) (lib.attrNames hosts);
      members = lib.concatStringsSep "\n" (
        lib.mapAttrsToList (
          name: host: "${name} ${host.tailnetAddress} ${toString nodes.${name}.groups}"
        ) hosts
      );
      systemctl = name: verb: description: {
        meta = { inherit description; };
        program = pkgs.writeShellApplication {
          inherit name;
          runtimeInputs = [ pkgs.openssh ];
          text = ''
            case ''${1-} in
            ${hostCases}  *) echo "${name}: no NixOS host named ''${1-}" >&2; exit 1 ;;
            esac
            ssh "deploy@$1" sudo /run/current-system/sw/bin/systemctl ${verb}
          '';
        };
      };
    in
    {
      apps.deploy = {
        meta.description = "deploy TARGET [--boot]: activate the committed configuration, which must be on origin's main, with magic rollback on a host, or on the online hosts of a deploy group (servers, workstations or all), over the tailnet; --boot sets the boot default only and has no rollback";
        program = pkgs.writeShellApplication {
          name = "deploy";
          runtimeInputs = [
            pkgs.git
            pkgs.gnugrep
            pkgs.jaq
            pkgs.tailscale
          ];
          text = ''
            target=''${1-}
            shift || true
            for arg in "$@"; do
              case $arg in
                --boot | --dry-activate | --remote-build | --debug-logs | -d) ;;
                *) echo "deploy: $arg is not allowed" >&2; exit 1 ;;
              esac
            done
            git diff --quiet HEAD || { echo "deploy: commit the tracked changes first" >&2; exit 1; }
            deploy=${lib.getExe pkgs.deploy-rs}
            case $target in
              ${lib.concatStringsSep " | " (lib.attrNames hosts)} | servers | workstations | all) ;;
              *) echo "deploy: name a host or a group (servers, workstations, all), not '$target'" >&2; exit 1 ;;
            esac
            git fetch -q origin main || echo "deploy: could not fetch origin's main, judging by the last fetched one" >&2
            git merge-base --is-ancestor HEAD refs/remotes/origin/main || {
              echo "deploy: HEAD is not on origin's main; deploy only a merged revision, whose check ran" >&2
              exit 1
            }
            case $target in
            ${deployCases}  *) ;;
            esac
            online=$(tailscale status --json | jaq -r '[.Self] + [.Peer[]?] | .[] | select(.Online) | .TailscaleIPs[]?')
            targets=()
            while read -r host address groups; do
              [ "$target" = all ] || [[ " $groups " == *" $target "* ]] || continue
              if grep -qxF "$address" <<< "$online"; then
                targets+=(".#$host")
              else
                echo "deploy: skipping $host, offline" >&2
              fi
            done <<< ${lib.escapeShellArg members}
            [ ''${#targets[@]} -gt 0 ] || { echo "deploy: no host in $target is online" >&2; exit 1; }
            groups=()
            [ "$target" = all ] || groups=(--groups "$target")
            exec "$deploy" --no-demarcate-output --targets "''${targets[@]}" "''${groups[@]}" "$@" -- --quiet
          '';
        };
      };
      apps.reboot =
        systemctl "reboot" "reboot"
          "reboot HOST: reboot a NixOS host over the tailnet as the deploy account, e.g. after deploy --boot";
      apps.shutdown =
        systemctl "shutdown" "poweroff"
          "shutdown HOST: power off a NixOS host over the tailnet as the deploy account, at once and without asking; bastion and beast come back from the UniFi console's Wake-on-LAN, edge through the wake app, where it waits for its disk passphrase";
    };
}
