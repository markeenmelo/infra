_:
let
  common =
    { lib, ... }:
    {
      nix.settings = {
        experimental-features = [
          "nix-command"
          "flakes"
        ];
        connect-timeout = 2;
        download-attempts = 2;
        fallback = true;
        substituters = lib.mkAfter [
          "https://cache.numtide.com?priority=50"
          "https://nix-community.cachix.org?priority=50"
          "https://microvm.cachix.org?priority=50"
          "https://noctalia.cachix.org?priority=50"
          "https://cache.nixos-cuda.org?priority=60"
        ];
        trusted-public-keys = lib.mkAfter [
          "niks3.numtide.com-1:DTx8wZduET09hRmMtKdQDxNNthLQETkc/yaX7M4qK0g="
          "nix-community.cachix.org-1:mB9FSh9qf2dCimDSUo8Zy7bkq5CX+/rkCWyvRCYg3Fs="
          "microvm.cachix.org-1:oXnBc6hRE3eX5rSYdRyMYXnfzcCxC7yKPTbZXALsqys="
          "noctalia.cachix.org-1:pCOR47nnMEo5thcxNDtzWpOxNFQsBRglJzxWPp3dkU4="
          "cache.nixos-cuda.org:74DUi4Ye579gUqzH4ziL9IyiJBlDpMRn9MBN8oNan9M="
        ];
      };
    };
  nh =
    { lib, ... }:
    {
      programs.nh = {
        enable = true;
        clean = {
          enable = true;
          extraArgs = "--keep 2";
        };
      };
    };
in
{
  flake.modules.nixos.desktop = nh;

  flake.modules.nixos.base =
    {
      config,
      lib,
      pkgs,
      ...
    }:
    {
      imports = [ common ];
      environment.systemPackages = [ pkgs.ghostty.terminfo ];
      nix = {
        channel.enable = false;
        settings = {
          allowed-users = [ "@wheel" ];
          auto-optimise-store = true;
        };
        gc = lib.mkIf (!config.programs.nh.enable) {
          automatic = true;
          dates = "weekly";
        };
      };
      systemd.services.nix-gc.serviceConfig.ExecStartPre =
        lib.mkIf (!config.programs.nh.enable)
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
        };
      };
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
