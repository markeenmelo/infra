{
  config,
  inputs,
  ...
}:
let
  inherit (config.fleet.hosts.bastion) system;
  layout = lib: root: {
    type = "gpt";
    partitions = {
      boot = {
        type = lib.mkDefault "EF00";
        size = lib.mkDefault "2G";
        content = {
          type = "filesystem";
          format = "vfat";
          mountpoint = "/boot";
          mountOptions = [ "umask=0077" ];
        };
      };
      state = {
        size = "100%";
        content = {
          type = "luks";
          name = "state";
          settings.allowDiscards = true;
          content = root;
        };
      };
    };
  };
  keyFile = "/tmp/secret.key";
  probeWith =
    storage: extra:
    inputs.nixpkgs.lib.nixosSystem {
      modules = [
        inputs.disko.nixosModules.disko
        inputs.preservation.nixosModules.preservation
        storage
        (
          { pkgs, ... }:
          {
            nixpkgs.hostPlatform = system;
            system.stateVersion = "26.05";
            disko.devices.disk.os.device = "/dev/vda";
            preservation.preserveAt."/persist".directories = [ "/var/lib/probe" ];
            boot.initrd.secrets.${keyFile} = pkgs.writeText "secret.key" "secretsecret";
          }
        )
        extra
      ];
    };
  keyed.disko.devices.disk.os.content.partitions.state.content.settings = { inherit keyFile; };
  probe = probeWith config.flake.modules.nixos.storage keyed;
  probePerlless = probeWith config.flake.modules.nixos.storage (
    { modulesPath, ... }:
    {
      imports = [
        (modulesPath + "/profiles/perlless.nix")
        keyed
      ];
      boot.loader.limine = {
        enable = true;
        efiInstallAsRemovable = true;
      };
      users = {
        users.probe = {
          isSystemUser = true;
          group = "probe";
        };
        groups.probe = { };
      };
    }
  );
  probeMigration = probeWith config.flake.modules.nixos.storage (
    { config, lib, ... }:
    {
      imports = [ keyed ];
      boot.loader.limine = {
        enable = true;
        efiInstallAsRemovable = true;
      };
      preservation.preserveAt."/persist".directories = [
        {
          directory = "/etc/probe";
          mode = "0700";
        }
      ];
      users = {
        mutableUsers = false;
        allowNoPasswordLogin = true;
        users = {
          probe = {
            isSystemUser = true;
            group = "probe";
          };
          retired = lib.mkIf (!config.isSpecialisation) {
            isSystemUser = true;
            group = "retired";
          };
        };
        groups = {
          probe = { };
          retired = lib.mkIf (!config.isSpecialisation) { };
        };
      };
      system.etc.overlay.enable = lib.mkIf (!config.isSpecialisation) (lib.mkForce false);
      services.userborn.enable = lib.mkIf (!config.isSpecialisation) (lib.mkForce false);
      specialisation.userborn.configuration = {
        users = {
          users.fresh = {
            isSystemUser = true;
            group = "fresh";
          };
          groups.fresh = { };
        };
      };
    }
  );
  survivesReboot = ''
    machine.wait_for_unit("multi-user.target")
    machine.succeed("touch /stray /var/lib/probe/kept")
    machine_id = machine.succeed("cat /etc/machine-id")
    root_id = machine.succeed("btrfs inspect-internal rootid /")
    machine.shutdown()
    machine.start()
    machine.wait_for_unit("multi-user.target")
    machine.fail("test -e /stray")
    machine.succeed("test -e /var/lib/probe/kept")
    assert machine.succeed("cat /etc/machine-id") == machine_id, "machine-id changed across a reboot"
    assert machine.succeed("btrfs inspect-internal rootid /") != root_id, "root subvolume was not recreated"
  '';
in
{
  flake.modules.nixos.base.imports = [ config.flake.modules.nixos.storage ];

  flake.checks.${system} = {
    storage = inputs.disko.lib.testLib.makeDiskoTest {
      pkgs = inputs.nixpkgs.legacyPackages.${system};
      name = "storage";
      disko-config.disko.devices = probe.config.disko.devices;
      inherit (probe) extendModules;
      extraTestScript = ''
        machine.succeed("cryptsetup status state")
      ''
      + survivesReboot;
    };
    storage-perlless = inputs.disko.lib.testLib.makeDiskoTest {
      pkgs = inputs.nixpkgs.legacyPackages.${system};
      name = "storage-perlless";
      disko-config.disko.devices = probePerlless.config.disko.devices;
      inherit (probePerlless) extendModules;
      extraTestScript = ''
        machine.wait_for_unit("multi-user.target")
        machine.succeed("findmnt --types overlay /etc")
        machine.succeed("test -s /persist/var/lib/nixos/passwd")
        probe_id = machine.succeed("id -u probe")
      ''
      + survivesReboot
      + ''
        assert machine.succeed("id -u probe") == probe_id, "an account's id changed across a reboot"
      '';
    };
    storage-userborn-migration = inputs.disko.lib.testLib.makeDiskoTest {
      pkgs = inputs.nixpkgs.legacyPackages.${system};
      name = "storage-userborn-migration";
      disko-config.disko.devices = probeMigration.config.disko.devices;
      inherit (probeMigration) extendModules;
      extraTestScript = ''
        machine.wait_for_unit("multi-user.target")
        machine.fail("findmnt --types overlay /etc")
        machine.succeed("test -s /var/lib/nixos/uid-map")
        machine.succeed("sed -i -E 's/\"probe\":[0-9]+/\"probe\":950/' /var/lib/nixos/uid-map /var/lib/nixos/gid-map")
        machine.shutdown()
        machine.start()
        machine.wait_for_unit("multi-user.target")
        probe_ids = machine.succeed("id -u probe; id -g probe")
        assert probe_ids == "950\n950\n", "Perl activation did not revive probe's ids from the edited maps"
        retired_ids = machine.succeed("id -u retired; id -g retired").split()
        machine.succeed("install -d -o probe -g probe /var/lib/probe/owned")
        machine.succeed("echo kept > /etc/probe/connection")
        machine_id = machine.succeed("cat /etc/machine-id")
        status, output = machine.execute("$(readlink -f /run/current-system/specialisation/userborn)/bin/switch-to-configuration test 2>&1")
        assert status != 0 and "/etc is not an overlay yet" in output, f"the etc-overlay check did not refuse a live switch: {output}"
        machine.fail("findmnt --types overlay /etc")
        machine.succeed(
          "$(readlink -f /run/current-system/specialisation/userborn)/bin/switch-to-configuration boot"
        )
        fresh_ids = None
        for boot in ("first userborn boot", "second userborn boot"):
            machine.shutdown()
            machine.start()
            machine.wait_for_unit("multi-user.target")
            machine.succeed("findmnt --types overlay /etc")
            machine.succeed("systemctl is-active userborn")
            assert machine.succeed("id -u probe; id -g probe") == probe_ids, f"probe's ids changed on the {boot}"
            assert machine.succeed("stat --printf '%u\\n%g\\n' /var/lib/probe/owned") == probe_ids, f"probe's file changed owner on the {boot}"
            ids = machine.succeed("id -u fresh; id -g fresh")
            assert fresh_ids in (None, ids), f"the account userborn made changed ids on the {boot}"
            fresh_ids = ids
            assert ids.split()[0] not in (probe_ids.split()[0], retired_ids[0]), f"a new account took a recorded uid on the {boot}"
            assert ids.split()[1] not in (probe_ids.split()[1], retired_ids[1]), f"a new group took a recorded gid on the {boot}"
            assert machine.succeed("cat /etc/probe/connection") == "kept\n", f"the preserved /etc directory was lost on the {boot}"
            assert machine.succeed("cat /etc/machine-id") == machine_id, f"machine-id changed on the {boot}"
      '';
    };
  };

  flake.modules.nixos.storage =
    {
      config,
      lib,
      pkgs,
      utils,
      ...
    }:
    let
      root = config.fileSystems."/".device;
      btrfs = {
        type = "btrfs";
        subvolumes = lib.genAttrs [ "root" "nix" "persist" ] (name: {
          mountpoint = if name == "root" then "/" else "/${name}";
          mountOptions = [
            "compress=zstd"
            "noatime"
          ];
        });
      };
    in
    {
      imports = [
        inputs.disko.nixosModules.disko
        inputs.preservation.nixosModules.preservation
      ];
      config = {
        disko.devices.disk.os.content = layout lib btrfs;
        fileSystems."/persist".neededForBoot = true;
        system.etc.overlay.enable = true;
        system.preSwitchChecks.etc-overlay = lib.mkIf config.system.etc.overlay.enable ''
          case "$2" in
            switch | test)
              ${lib.getExe' pkgs.util-linux "findmnt"} --types overlay /etc > /dev/null || {
                echo "/etc is not an overlay yet: deploy this host with --boot, then reboot" >&2
                exit 1
              }
              ;;
          esac
        '';
        services.userborn = {
          enable = true;
          passwordFilesLocation = "/var/lib/nixos";
        };
        services.btrfs.autoScrub = {
          enable = true;
          fileSystems = [ "/persist" ];
        };

        boot.initrd.systemd.services.root-reset = {
          wantedBy = [ "initrd.target" ];
          requiredBy = [ "sysroot.mount" ];
          requires = [ "${utils.escapeSystemdPath root}.device" ];
          after = [ "${utils.escapeSystemdPath root}.device" ];
          before = [ "sysroot.mount" ];
          unitConfig.DefaultDependencies = "no";
          serviceConfig = {
            Type = "oneshot";
            RemainAfterExit = true;
          };
          enableStrictShellChecks = true;
          script = ''
            mkdir -p /btrfs
            mount -t btrfs -o subvol=/ ${root} /btrfs
            if [ -e /btrfs/root ]; then
              btrfs subvolume delete --recursive /btrfs/root
            fi
            btrfs subvolume create /btrfs/root
            umount /btrfs
          '';
        };

        preservation = {
          enable = true;
          preserveAt."/persist" = {
            directories = [
              {
                directory = "/var/lib/nixos";
                inInitrd = true;
              }
              "/var/lib/systemd/timers"
            ];
            files = [
              {
                file = "/etc/machine-id";
                inInitrd = true;
              }
              {
                file = "/var/lib/systemd/random-seed";
                how = "symlink";
                inInitrd = true;
                configureParent = true;
              }
            ];
          };
        };
        systemd.suppressedSystemUnits = [ "systemd-machine-id-commit.service" ];
      };
    };

}
