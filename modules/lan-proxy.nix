{ config, ... }:
let
  inherit (config.flake.modules.nixos) caddy;
  inherit (config.fleet) domain hosts;
in
{
  flake.modules.nixos.lan-proxy =
    { config, lib, ... }:
    let
      tailnet = hosts.${config.networking.hostName}.tailnetAddress;
      inherit (hosts) edge;
      tailscale = config.services.tailscale.interfaceName;
    in
    {
      imports = [ caddy ];
      assertions = [
        {
          assertion = edge.tailnetAddress6 != null;
          message = "lan-proxy: fleet.hosts.edge.tailnetAddress6 is unset, so the LAN proxy cannot drop the edge over IPv6; set it from `tailscale ip -6 edge`.";
        }
        {
          assertion = lib.all (name: !lib.hasInfix "." name) (lib.attrNames config.fleet.web.clients);
          message = "lan-proxy: a fleet.web.clients name holds a dot, so its Caddy matchers could collide with another client's.";
        }
        {
          assertion = lib.all (
            client:
            lib.all (app: lib.elem app client.apps && config.fleet.web.apps ? ${app}) (
              lib.attrNames client.paths
            )
          ) (lib.attrValues config.fleet.web.clients);
          message = "lan-proxy: a fleet.web.clients entry limits paths of an app it does not list in `apps`, or that fleet.web.apps does not serve, so the limit would match nothing.";
        }
      ];
      services.caddy.virtualHosts."*.${domain}" = {
        logFormat = null;
        extraConfig = lib.mkMerge [
          (lib.mkBefore ''
            import porkbun
            import identity
            import headers
          '')
          (lib.mkBefore (
            lib.concatStringsSep "\n" (
              lib.mapAttrsToList (name: client: ''
                @client.${name} {
                  remote_ip ${toString client.addresses}
                  not host ${toString (map (app: "${app}.${domain}") client.apps)}
                }
                handle @client.${name} {
                  abort
                }
                ${lib.concatStrings (
                  lib.mapAttrsToList (app: paths: ''
                    @client.${name}.${app} {
                      remote_ip ${toString client.addresses}
                      host ${app}.${domain}
                      not path ${toString paths}
                    }
                    handle @client.${name}.${app} {
                      abort
                    }
                  '') client.paths
                )}
              '') config.fleet.web.clients
            )
          ))
          (lib.concatStrings (
            lib.mapAttrsToList (name: app: ''
              @${name} host ${name}.${domain}
              handle @${name} {
                ${lib.optionalString app.forwardAuth "import authelia"}
                ${lib.optionalString app.media "import media"}
                ${lib.optionalString (name != "auth") "import session"}
                ${lib.concatImapStrings (i: matcher: ''
                  @${name}-blocked-${toString i} {
                    ${matcher}
                  }
                  respond @${name}-blocked-${toString i} 404
                '') app.blocked}
                reverse_proxy ${app.address}:${toString app.port} {
                  stream_close_delay 5m
                }
              }
            '') config.fleet.web.apps
          ))
          (lib.mkAfter ''
            handle {
              abort
            }
          '')
        ];
      };
      services.dnsmasq = {
        enable = true;
        resolveLocalQueries = false;
        settings = {
          interface = tailscale;
          bind-dynamic = true;
          no-resolv = true;
          no-hosts = true;
          address = [ "/${domain}/${tailnet}" ];
          local = [ "/${domain}/" ];
        };
      };
      networking.nftables.tables.lan-proxy-edge = {
        family = "inet";
        content = ''
          chain input {
            type filter hook input priority -200; policy accept;
            iifname "${tailscale}" ip saddr ${edge.tailnetAddress} meta l4proto { tcp, udp } th dport { 80, 443 } drop
            iifname "${tailscale}" ip6 saddr ${edge.tailnetAddress6} meta l4proto { tcp, udp } th dport { 80, 443 } drop
          }
        '';
      };
      networking.firewall = {
        allowedTCPPorts = [
          80
          443
        ];
        allowedUDPPorts = [ 443 ];
        interfaces.${tailscale} = {
          allowedTCPPorts = [ 53 ];
          allowedUDPPorts = [ 53 ];
        };
      };
    };
}
