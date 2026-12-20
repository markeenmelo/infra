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
      tailscale = config.services.tailscale.interfaceName;
    in
    {
      imports = [ caddy ];
      assertions = [
        {
          assertion = lib.all (name: !config.fleet.web.apps ? ${name}) (
            lib.attrNames config.fleet.web.clients
          );
          message = "lan-proxy: a fleet.web.clients entry shares its name with a fleet.web.apps entry, and both render as one Caddy matcher.";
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
                @${name} {
                  remote_ip ${toString client.addresses}
                  not host ${toString (map (app: "${app}.${domain}") client.apps)}
                }
                handle @${name} {
                  abort
                }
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
                reverse_proxy ${app.address}:${toString app.port}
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
        };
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
