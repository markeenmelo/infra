{
  config,
  lib,
  inputs,
  ...
}:
let
  octet = "(25[0-5]|2[0-4][0-9]|1?[0-9]?[0-9])";
  ipv4 = lib.types.strMatching "${octet}(\\.${octet}){3}";
in
{
  options.fleet.operators = lib.mkOption {
    type = lib.types.listOf lib.types.str;
    description = "Hosts the operator works and deploys from, by name: the `tofu` app hands them to `opentofu/tailscale` as `fleet.operators`, bastion lets them reach the state database and open the start page without a sign-in, their Zen and Helium open that page as their home, and the Server login alert accepts `deploy` logins from them.";
  };

  options.fleet.phoneAddresses = lib.mkOption {
    type = lib.types.listOf lib.types.str;
    description = "The tailnet IPv4 and IPv6 addresses, in that order, of `grafite`, the operator's phone: the `tofu` app hands them to `opentofu/tailscale`, whose plan fails when they drift from the device, and bastion opens the start page and Frigate to the first without a sign-in.";
  };

  options.fleet.hosts = lib.mkOption {
    description = "Fleet members; `modules/hosts/NAME/` is the only writer of `fleet.hosts.NAME`.";
    default = { };
    type = lib.types.attrsOf (
      lib.types.submodule {
        options = {
          system = lib.mkOption {
            type = lib.types.enum [
              "x86_64-linux"
              "aarch64-linux"
            ];
            default = "x86_64-linux";
            description = "Nix system the host runs; sets `nixpkgs.hostPlatform`.";
          };
          tailnetAddress = lib.mkOption {
            type = lib.types.strMatching "100\\.(6[4-9]|[7-9][0-9]|1[01][0-9]|12[0-7])\\.${octet}\\.${octet}";
            description = "The host's Tailscale IPv4 address, in Tailscale's 100.64.0.0/10, kept across reinstalls by its carried tailnet identity; the `tofu` app hands it to `opentofu/tailscale` as `fleet.hosts`.";
          };
          tailnetAddress6 = lib.mkOption {
            type = lib.types.nullOr (lib.types.strMatching "fd7a:115c:a1e0::[0-9a-f]{1,4}:[0-9a-f]{1,4}");
            default = null;
            description = "The host's Tailscale IPv6 address, for a host whose IPv6 traffic a rule must match; kept across reinstalls like `tailnetAddress`.";
          };
          publicAddress = lib.mkOption {
            type = lib.types.nullOr ipv4;
            default = null;
            description = "The host's public IPv4 address, for a host the internet reaches; the `tofu` app hands the edge's to `opentofu/porkbun` as `fleet.edge_address`, and bastion probes from outside each that publishes apps.";
          };
          lan = lib.mkOption {
            type = lib.types.nullOr (
              lib.types.submodule {
                options = {
                  address = lib.mkOption {
                    type = ipv4;
                    description = "IPv4 address the host holds on its LAN.";
                  };
                  gateway = lib.mkOption {
                    type = ipv4;
                    description = "The LAN's UniFi gateway, which is also its controller.";
                  };
                  mac = lib.mkOption {
                    type = lib.types.strMatching "([0-9a-f]{2}:){5}[0-9a-f]{2}";
                    description = "MAC address of the uplink, which the gateway fixes `address` to.";
                  };
                  gameCache = lib.mkOption {
                    type = lib.types.nullOr ipv4;
                    default = null;
                    description = "Second address on the same LAN where the host's game download cache answers; DNS points the cached download names at it.";
                  };
                  syslogPort = lib.mkOption {
                    type = lib.types.port;
                    description = "UDP port on `address` that takes the gateway's syslog.";
                  };
                  routes = lib.mkOption {
                    type = lib.types.attrsOf (lib.types.strMatching "${octet}(\\.${octet}){3}/(3[0-2]|[12]?[0-9])");
                    description = "LAN subnets, by name, the host advertises to the tailnet as their router; the `tofu` app hands them to `opentofu/tailscale` as `fleet.routes`.";
                  };
                };
              }
            );
            default = null;
            description = "A host wired to the LAN at a fixed address; the `tofu` app hands these to `opentofu/unifi` and `opentofu/tailscale` as `fleet.lan`.";
          };
          alwaysOn = lib.mkOption {
            type = lib.types.bool;
            default = true;
            description = "Whether the host is meant to be up at all times: bastion alerts when an always-on host's metrics or logs stop; false for a machine that is switched off or asleep at will.";
          };
          telemetry = lib.mkOption {
            type = lib.types.nullOr (
              lib.types.submodule {
                options = {
                  metrics = lib.mkOption {
                    type = lib.types.port;
                    description = "Port on bastion's tailnet address that takes this host's remote-written metrics.";
                  };
                  logs = lib.mkOption {
                    type = lib.types.port;
                    description = "Port on bastion's tailnet address that takes this host's pushed logs.";
                  };
                };
              }
            );
            default = null;
            description = "Ports a host that imports `telemetry` pushes to; bastion's Alloy listens on each, stamps the host label and admits only that host's tailnet address.";
          };
          unlock = lib.mkOption {
            type = lib.types.nullOr (
              lib.types.submodule {
                options = {
                  port = lib.mkOption {
                    type = lib.types.port;
                    description = "TCP port on `publicAddress` where the initrd's sshd takes the disk passphrase; the `tofu` app hands these to `opentofu/oracle` as `fleet.unlock_ports`.";
                  };
                  hostKey = lib.mkOption {
                    type = lib.types.strMatching "ssh-ed25519 [A-Za-z0-9+/]+";
                    description = "Public half of the host key the initrd's sshd presents, which the `unlock` app pins; it is not the host's own key, since its private half sits unencrypted on the boot partition.";
                  };
                };
              }
            );
            default = null;
            description = "A host that imports `unlock`: its state partition has no TPM to open it, so the operator sends the passphrase over SSH to the initrd.";
          };
          module = lib.mkOption {
            type = lib.types.deferredModuleWith { staticModules = [ { _class = "nixos"; } ]; };
            default = { };
            description = "Host facts, the named `flake.modules.nixos` values it imports, and host-only contributions from concerns.";
          };
        };
      }
    );
  };

  config.flake = {
    nixosConfigurations = lib.mapAttrs (
      name: host:
      inputs.nixpkgs.lib.nixosSystem {
        modules = [
          config.flake.modules.nixos.base
          host.module
          {
            networking.hostName = name;
            nixpkgs.hostPlatform = host.system;
          }
        ];
      }
    ) config.fleet.hosts;

    checks = lib.foldlAttrs (
      acc: name: host:
      lib.recursiveUpdate acc {
        ${host.system}."disko-${name}" =
          config.flake.nixosConfigurations.${name}.config.system.build.diskoScript;
      }
    ) { } config.fleet.hosts;
  };
}
