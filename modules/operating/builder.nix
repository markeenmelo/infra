{ config, lib, ... }:
let
  inherit (config.fleet) hosts;
  inherit (config.flake.modules.nixos) niks3-cache niks3-upload;
  builders = {
    bastion = {
      hostKey = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAICMInx05Ck0g1CMi7PlOOxABh/o8rDFnZAJxNXwPgiih";
      maxJobs = 2;
      speedFactor = 1;
    };
  };
  # the key each admin client's nix daemon presents to bastion; private half is nix-build-ssh-key
  builderKeys = {
    thinkpad = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIEDFHuli2Hq2SXHpI0ssAe+F/No0lEGfGXnh/0F3hEsf";
    beast = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIGCsa2+ytntO4vN0twxqwH4jcygfniekz6Ydwbl6JtYb";
  };
in
{
  config.flake.modules.nixos.builder =
    { config, lib, ... }:
    let
      private = import ./_private-ranges.nix;
      builds = "meta skgid ${toString config.users.groups.nixbld.gid}";
    in
    {
      imports = [
        niks3-cache
        niks3-upload
      ];
      nix.settings = {
        substituters = lib.mkAfter [
          "https://nix-community.cachix.org?priority=50"
          "https://microvm.cachix.org?priority=50"
          "https://cache.numtide.com?priority=50"
          "https://hackr.snowstead.com/rexia?priority=50"
          "https://noctalia.cachix.org?priority=50"
          "https://cache.nixos-cuda.org?priority=50"
        ];
        trusted-public-keys = lib.mkAfter [
          "nix-community.cachix.org-1:mB9FSh9qf2dCimDSUo8Zy7bkq5CX+/rkCWyvRCYg3Fs="
          "microvm.cachix.org-1:oXnBc6hRE3eX5rSYdRyMYXnfzcCxC7yKPTbZXALsqys="
          "niks3.numtide.com-1:DTx8wZduET09hRmMtKdQDxNNthLQETkc/yaX7M4qK0g="
          "snowstead-1-189-01a29cc9-9b94-7159-a6fb-5da51f637d88:jnFq/VmcVbV+rigVh/kJF512EIuFDtGVLwM9pPwzLUI="
          "noctalia.cachix.org-1:pCOR47nnMEo5thcxNDtzWpOxNFQsBRglJzxWPp3dkU4="
          "cache.nixos-cuda.org:74DUi4Ye579gUqzH4ziL9IyiJBlDpMRn9MBN8oNan9M="
        ];
      };
      networking.nftables.tables.build-egress = {
        family = "inet";
        content = ''
          chain output {
            type filter hook output priority -150; policy accept;
            ${builds} ip daddr { ${lib.concatStringsSep ", " private} } reject
            ${builds} meta nfproto ipv6 ip6 daddr != ::1 reject
            ${builds} oifname "lo" ct state established,related accept
            ${builds} oifname "lo" ip daddr 127.0.0.53 meta l4proto { tcp, udp } th dport 53 accept
            ${builds} oifname "lo" tcp dport 443 accept
            ${builds} oifname "lo" reject
          }
        '';
      };
      services.openssh.settings.AllowUsers = [ "nix-ssh" ];
      nix = {
        sshServe = {
          enable = true;
          protocol = "ssh-ng";
          write = true;
          trusted = true;
          keys = lib.mapAttrsToList (
            name: key: ''restrict,from="${hosts.${name}.tailnetAddress}" ${key}''
          ) builderKeys;
        };
        gc = {
          dates = "10:00 UTC";
          persistent = false;
        };
        settings = {
          min-free = 20 * 1024 * 1024 * 1024;
          max-free = 40 * 1024 * 1024 * 1024;
        };
      };
    };

  config.flake.modules.nixos.remote-builds =
    { config, lib, ... }:
    {
      imports = [ niks3-cache ];
      sops.secrets.nix-build-ssh-key = { };
      programs.ssh.extraConfig = lib.concatMapStrings (name: ''
        Host ${hosts.${name}.tailnetAddress}
          ConnectTimeout 5
          ServerAliveInterval 15
          ServerAliveCountMax 4
      '') (lib.attrNames builders);
      programs.ssh.knownHosts = lib.mapAttrs (name: builder: {
        hostNames = [ hosts.${name}.tailnetAddress ];
        publicKey = builder.hostKey;
      }) builders;
      nix = {
        distributedBuilds = true;
        settings = {
          builders-use-substitutes = true;
          max-jobs = 0;
        };
        buildMachines = lib.mapAttrsToList (name: builder: {
          hostName = hosts.${name}.tailnetAddress;
          protocol = "ssh-ng";
          sshUser = "nix-ssh";
          sshKey = config.sops.secrets.nix-build-ssh-key.path;
          systems = [
            hosts.${name}.system
            "i686-linux"
          ];
          inherit (builder) maxJobs speedFactor;
          supportedFeatures = [
            "big-parallel"
            "kvm"
            "nixos-test"
          ];
        }) builders;
      };
    };
}
