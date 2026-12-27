{
  flake.modules.nixos.server =
    {
      lib,
      modulesPath,
      pkgs,
      ...
    }:
    {
      imports = [ (modulesPath + "/profiles/minimal.nix") ];
      boot = {
        kernel.sysctl = {
          "kernel.sysrq" = 0;
          "kernel.io_uring_disabled" = 2;
          "kernel.yama.ptrace_scope" = 2;
          "vm.mmap_rnd_bits" = if pkgs.stdenv.hostPlatform.isAarch64 then 33 else 32;
          "vm.mmap_rnd_compat_bits" = 16;
        };
        kernelParams = [
          "randomize_kstack_offset=on"
          "systemd.ssh_auto=no"
        ]
        ++ lib.optional pkgs.stdenv.hostPlatform.isx86_64 "vsyscall=none";
        blacklistedKernelModules = [
          "appletalk"
          "atm"
          "ax25"
          "bluetooth"
          "caif"
          "can"
          "hfs"
          "hfsplus"
          "kcm"
          "netrom"
          "nfc"
          "phonet"
          "qrtr"
          "rose"
          "rxrpc"
          "smc"
          "udf"
          "x25"
        ];
        loader.limine.extraConfig = "graphics: no";
      };
      networking.useNetworkd = true;
      nixpkgs.flake = {
        setFlakeRegistry = false;
        setNixPath = false;
      };
      programs = {
        bash.completion.enable = false;
        ssh.systemd-ssh-proxy.enable = false;
      };
      security.sudo-rs.execWheelOnly = true;
      users.users.deploy.extraGroups = [ "wheel" ];
      security.wrappers =
        lib.genAttrs
          [
            "mount"
            "newgidmap"
            "newgrp"
            "newuidmap"
            "sg"
            "su"
            "sudoedit"
            "umount"
          ]
          (_: {
            enable = false;
          });
      services = {
        getty.enable = false;
        logrotate.enable = true;
        openssh.allowSFTP = false;
        tailscale = {
          extraUpFlags = [
            "--reset"
            "--accept-dns=false"
          ];
          extraSetFlags = [ "--accept-dns=false" ];
        };
      };
      systemd = lib.genAttrs [ "services" "sockets" ] (
        _:
        lib.genAttrs [ "systemd-importd" "systemd-machined" ] (_: {
          enable = false;
        })
      );
      xdg.menus.enable = false;
    };
}
