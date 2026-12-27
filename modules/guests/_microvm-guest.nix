{
  tap,
  mac,
  hostSecrets,
  guestSecrets,
  hostAddress,
  guestAddress,
}:
{ config, lib, ... }:
{
  system.stateVersion = "26.05";
  microvm = {
    hypervisor = "cloud-hypervisor";
    balloon = true;
    vcpu = 2;
    interfaces = [
      {
        type = "tap";
        id = tap;
        inherit mac;
      }
    ];
    shares = [
      {
        proto = "virtiofs";
        tag = "secrets";
        source = hostSecrets;
        mountPoint = guestSecrets;
        readOnly = true;
      }
    ];
  };
  fileSystems = {
    "/var/lib".neededForBoot = true;
    ${guestSecrets}.options = lib.mkBefore [
      "nosuid"
      "nodev"
      "noexec"
    ];
  };
  services.journald.settings.Journal.ForwardToConsole = false;
  security.sudo.enable = false;
  zramSwap.enable = true;
  users = {
    mutableUsers = false;
    allowNoPasswordLogin = true;
  };
  system.etc.overlay.enable = true;
  services.userborn = {
    enable = true;
    passwordFilesLocation = "/var/lib/accounts";
    importLegacyState = false;
  };

  networking.useDHCP = false;
  networking.nameservers = import ./_tailnet-resolvers.nix;
  systemd.network.networks."10-uplink" = {
    address = [ "${guestAddress}/24" ];
    gateway = [ hostAddress ];
    networkConfig = {
      IPv6AcceptRA = false;
      LinkLocalAddressing = "no";
    };
  };
  networking.firewall.interfaces.${config.services.tailscale.interfaceName}.allowedTCPPorts =
    config.services.openssh.ports;

  services.tailscale = {
    enable = true;
    openFirewall = true;
    authKeyFile = "${guestSecrets}/tailscale-auth-key";
    disableTaildrop = true;
    extraUpFlags = [
      "--reset"
      "--accept-dns=false"
    ];
  };
  systemd.services.tailscaled-autoconnect.unitConfig.RequiresMountsFor = guestSecrets;

  services.openssh = {
    enable = true;
    openFirewall = false;
    authorizedKeysInHomedir = false;
    settings = {
      PasswordAuthentication = false;
      KbdInteractiveAuthentication = false;
      PermitRootLogin = "no";
      AllowAgentForwarding = false;
      AllowTcpForwarding = "no";
      AllowStreamLocalForwarding = "no";
    };
    hostKeys = [
      {
        path = "/var/lib/ssh/ssh_host_ed25519_key";
        type = "ed25519";
      }
    ];
  };
}
