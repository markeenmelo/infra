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
  remoteBuilds =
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
  buildHost = _: {
    imports = [
      niks3-cache
      niks3-upload
    ];
    nix.sshServe = {
      enable = true;
      protocol = "ssh-ng";
      write = true;
      trusted = true;
      keys = lib.mapAttrsToList (
        name: key: ''restrict,from="${hosts.${name}.tailnetAddress}" ${key}''
      ) builderKeys;
    };
    services.openssh.settings.AllowUsers = [ "nix-ssh" ];
  };
in
{
  config.flake.modules.nixos.builder = {
    imports = [ buildHost ];
    nix = {
      gc = {
        dates = "03:15 UTC";
        persistent = false;
      };
      settings = {
        min-free = 20 * 1024 * 1024 * 1024;
        max-free = 40 * 1024 * 1024 * 1024;
      };
    };
  };

  config.flake.modules.nixos.cache-client = niks3-cache;

  config.flake.modules.nixos.remote-builds = {
    imports = [ remoteBuilds ];
    nix.settings.max-jobs = 0;
  };
}
