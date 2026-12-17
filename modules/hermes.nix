{
  config,
  inputs,
  ...
}:
let
  inherit (config.fleet) domain;
  hostname = "hermes.${domain}";
  tap = "vm-hermes";
  hostAddress = "10.202.0.1";
  guestAddress = "10.202.0.2";
  mac = "02:00:00:00:00:02";
  hostSecrets = "/run/hermes-secrets";
  guestSecrets = "/run/host-secrets";
  uiPort = 9120;
  hermesId = 1100;
  operatorKey = import ./_operator-key.nix;

  guest =
    {
      config,
      lib,
      pkgs,
      ...
    }:
    let
      inherit (config.services.hermes-agent) user group;
    in
    {
      imports = [ inputs.hermes-agent.nixosModules.default ];
      system.stateVersion = "26.05";
      microvm = {
        hypervisor = "cloud-hypervisor";
        balloon = true;
        interfaces = [
          {
            type = "tap";
            id = tap;
            inherit mac;
          }
        ];
        vcpu = 2;
        mem = 4096;
        shares = [
          {
            proto = "virtiofs";
            tag = "secrets";
            source = hostSecrets;
            mountPoint = guestSecrets;
            readOnly = true;
          }
        ];
        volumes = [
          {
            image = "state.img";
            label = "state";
            mountPoint = "/var/lib";
            size = 8 * 1024;
          }
        ];
      };
      fileSystems = {
        "/var/lib".neededForBoot = true;
        ${guestSecrets}.options = [
          "nosuid"
          "nodev"
          "noexec"
        ];
      };
      services.journald.settings.Journal.ForwardToConsole = false;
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
      # the tailnet's global resolvers, as in opentofu/tailscale
      networking.nameservers = [
        "76.76.2.2"
        "76.76.10.2"
      ];
      systemd.network.links."10-uplink" = {
        matchConfig.MACAddress = mac;
        linkConfig.Name = "uplink";
      };
      systemd.network.networks."10-uplink" = {
        matchConfig.Name = "uplink";
        address = [ "${guestAddress}/24" ];
        gateway = [ hostAddress ];
        networkConfig = {
          IPv6AcceptRA = false;
          LinkLocalAddressing = "no";
        };
      };
      networking.firewall.interfaces.uplink.allowedTCPPorts = [ uiPort ];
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
          AllowUsers = [ user ];
        };
        hostKeys = [
          {
            path = "/var/lib/ssh/ssh_host_ed25519_key";
            type = "ed25519";
          }
        ];
      };
      users.users.${user} = {
        uid = hermesId;
        openssh.authorizedKeys.keys = [ operatorKey ];
      };
      users.groups.${group}.gid = hermesId;

      services.hermes-agent = {
        enable = true;
        addToSystemPackages = true;
        settings = {
          webapp = {
            enabled = true;
            host = guestAddress;
            port = uiPort;
            public_url = "https://${hostname}";
          };
          dashboard = {
            trusted_proxies = [ hostAddress ];
            oauth = {
              provider = "self-hosted";
              self_hosted = {
                issuer = "https://auth.${domain}";
                client_id = "hermes";
              };
            };
          };
        };
      };
      systemd.services.hermes-agent = {
        wants = [ "network-online.target" ];
        after = [ "network-online.target" ];
      };
      # shortcut: upstream activation chowns before userborn creates the user, drop when it chowns in a unit after userborn
      systemd.services.hermes-config-owner = {
        requiredBy = [ "hermes-agent.service" ];
        before = [ "hermes-agent.service" ];
        serviceConfig = {
          Type = "oneshot";
          ExecStart = "${lib.getExe' pkgs.coreutils "chown"} --no-dereference ${user}:${group} ${config.services.hermes-agent.stateDir}/.hermes/config.yaml";
          ProtectSystem = "strict";
          ReadWritePaths = [ config.services.hermes-agent.stateDir ];
          ProtectHome = true;
          PrivateTmp = true;
          PrivateDevices = true;
          ProtectKernelTunables = true;
          ProtectControlGroups = true;
          CapabilityBoundingSet = [
            "CAP_CHOWN"
            "CAP_DAC_READ_SEARCH"
          ];
        };
      };
    };
in
{
  config.flake.modules.nixos.hermes =
    {
      config,
      lib,
      pkgs,
      ...
    }:
    let
      install = lib.getExe' pkgs.coreutils "install";
      secret = name: config.sops.secrets."hermes-${name}".path;
    in
    {
      imports = [ inputs.microvm.nixosModules.host ];

      microvm.host.installCommand = false;
      boot.kernel.sysctl."net.ipv4.conf.all.forwarding" = lib.mkDefault true;
      systemd.network.networks."20-hermes" = {
        matchConfig.Name = tap;
        address = [ "${hostAddress}/24" ];
        networkConfig = {
          IPv6AcceptRA = false;
          LinkLocalAddressing = "no";
        };
        linkConfig.RequiredForOnline = "no";
      };
      networking.nftables.tables.hermes = {
        family = "inet";
        content = ''
          chain input {
            type filter hook input priority -10; policy accept;
            iifname "${tap}" ct state established,related accept
            iifname "${tap}" drop
          }
          chain forward {
            type filter hook forward priority -10; policy accept;
            iifname "${tap}" meta nfproto ipv6 drop
            oifname "${tap}" ct state new drop
            iifname "${tap}" ip daddr { ${
              lib.concatStringsSep ", " (
                lib.sort lib.lessThan (import ./_private-ranges.nix ++ [ "127.0.0.0/8" ])
              )
            } } drop
            iifname "${tap}" oifname "${config.services.tailscale.interfaceName}" drop
          }
          chain postrouting {
            type nat hook postrouting priority srcnat; policy accept;
            iifname "${tap}" masquerade
          }
        '';
      };

      microvm.vms.hermes = {
        config = guest;
        restartIfChanged = true;
      };

      sops.secrets = {
        hermes-tailscale-auth-key.key = "hermes/tailscale-auth-key";
      };
      systemd.services = {
        "microvm-virtiofsd@hermes".serviceConfig.ExecStartPre = [
          "${install} -m 0400 ${secret "tailscale-auth-key"} ${hostSecrets}/tailscale-auth-key"
        ];
        "microvm@hermes" = {
          requires = [
            "install-microvm-hermes.service"
            "nftables.service"
          ];
          after = [ "nftables.service" ];
          serviceConfig = {
            CPUWeight = 50;
            UMask = "0077";
          };
        };
        hermes-state = {
          description = "Create the hermes MicroVM's state directory on its dataset";
          requiredBy = [ "install-microvm-hermes.service" ];
          before = [ "install-microvm-hermes.service" ];
          unitConfig.RequiresMountsFor = config.microvm.stateDir;
          restartIfChanged = false;
          serviceConfig = {
            Type = "oneshot";
            RemainAfterExit = true;
            ExecStart = "${lib.getExe' config.systemd.package "systemd-tmpfiles"} --create --prefix=${config.microvm.stateDir}/hermes";
          };
        };
      };

      fleet.web.apps.hermes = {
        port = uiPort;
        address = guestAddress;
      };
      fleet.oidc.clients.hermes = {
        client_name = "Hermes";
        public = true;
        people = [ "marcos" ];
        redirect_uris = [ "https://${hostname}/auth/callback" ];
      };
      fleet.loopbackGuards.hermes = {
        interface = tap;
        ports = [ uiPort ];
        users = [ config.services.caddy.user ];
      };
    };
}
