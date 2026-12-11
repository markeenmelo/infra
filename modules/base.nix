_:
let
  common = {
    nix.settings = {
      experimental-features = [
        "nix-command"
        "flakes"
      ];
      connect-timeout = 2;
      download-attempts = 2;
      fallback = true;
    };
  };
in
{
  flake.modules.nixos.base =
    {
      config,
      lib,
      ...
    }:
    {
      imports = [ common ];
      nix = {
        channel.enable = false;
        settings = {
          allowed-users = [ "@wheel" ];
          auto-optimise-store = true;
        };
        gc = {
          automatic = true;
          dates = lib.mkDefault "weekly";
        };
      };
      systemd.services.nix-gc.serviceConfig.ExecStartPre =
        "${lib.getExe' config.nix.package "nix-env"} --profile /nix/var/nix/profiles/system --delete-generations +2";
      documentation.enable = false;
      time.timeZone = "America/Toronto";
      boot = {
        loader = {
          efi.canTouchEfiVariables = lib.mkDefault true;
          limine = {
            enable = lib.mkDefault true;
            panicOnChecksumMismatch = true;
            maxGenerations = lib.mkDefault 10;
          };
        };
        bcache.enable = false;
        kexec.enable = false;
        kernelParams = [
          "slab_nomerge"
          "page_alloc.shuffle=1"
        ];
        blacklistedKernelModules = [
          "sctp"
          "rds"
          "tipc"
          "cramfs"
          "freevxfs"
          "jffs2"
        ];
        kernel.sysctl = {
          "kernel.kptr_restrict" = 2;
          "fs.protected_fifos" = 2;
          "fs.protected_regular" = 2;
          "net.ipv4.conf.all.accept_redirects" = 0;
          "net.ipv4.conf.default.accept_redirects" = 0;
          "net.ipv4.conf.all.send_redirects" = 0;
          "net.ipv4.conf.default.send_redirects" = 0;
          "net.ipv4.conf.all.log_martians" = 1;
          "net.ipv4.conf.default.log_martians" = 1;
          "kernel.unprivileged_bpf_disabled" = 1;
          "net.core.bpf_jit_harden" = 2;
          "dev.tty.ldisc_autoload" = 0;
          "dev.tty.legacy_tiocsti" = 0;
          "net.ipv4.tcp_rfc1337" = 1;
          "vm.swappiness" = 180;
          "vm.page-cluster" = 0;
        };
      };
      zramSwap.enable = true;
      security.protectKernelImage = true;
      systemd.coredump.settings.Coredump.Storage = "none";
      environment = {
        defaultPackages = [ ];
        stub-ld.enable = false;
      };
      system.disableInstallerTools = true;
      programs.nano.enable = false;
      networking.useDHCP = false;
      services.resolved.settings.Resolve = {
        LLMNR = false;
        MulticastDNS = false;
      };
      services.ntpd-rs.enable = true;
      services.journald.settings.Journal = {
        Storage = lib.mkDefault "persistent";
        SystemMaxUse = "256M";
      };
      preservation.preserveAt."/persist".directories = lib.mkIf (
        config.services.journald.settings.Journal.Storage == "persistent"
      ) [ "/var/log/journal" ];
    };
}
