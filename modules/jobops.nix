{ config, ... }:
let
  inherit (config.fleet) domain;
  port = 3001;
  root = "/srv/jobops";
  hostname = "jobops.${domain}";
in
{
  flake.modules.nixos.jobops =
    {
      config,
      lib,
      ...
    }:
    let
      vpn = config.nixflix.vpn.namespace;
      inherit (config.vpnNamespaces.${vpn}) namespaceAddress bridgeAddress;
    in
    {
      assertions = [
        {
          assertion = config.networking.nftables.tables ? arr;
          message = "jobops runs in the arr apps' PIA namespace and relies on the arr nftables table to confine it: import arr on the same host.";
        }
      ];
      virtualisation.oci-containers.containers.jobops = {
        # v0.14.0, linux/amd64
        image = "ghcr.io/dakheera47/job-ops@sha256:48b629cd26eb8a6040792f548293e664c5a075908bed858b1c9ba6c89308fa19";
        environment = {
          TZ = config.time.timeZone;
          JOBOPS_PUBLIC_BASE_URL = "https://${hostname}";
          JOBOPS_DISABLE_ANALYTICS = "true";
          SSO_OIDC_ISSUER_URL = "https://auth.${domain}";
          SSO_OIDC_CLIENT_ID = "jobops";
          SSO_OIDC_DISPLAY_NAME = "Authelia";
        };
        volumes = [ "${root}:/app/data" ];
        extraOptions = [
          "--network=ns:/run/netns/${vpn}"
          "--security-opt=no-new-privileges"
          "--add-host=auth.${domain}:${bridgeAddress}"
        ];
      };
      systemd.services.podman-jobops = {
        vpnConfinement = {
          enable = true;
          vpnNamespace = vpn;
        };
        unitConfig.RequiresMountsFor = root;
        serviceConfig.ExecStartPre = [
          "+${lib.getExe' config.systemd.package "systemd-tmpfiles"} --create --prefix=${root}"
        ];
      };
      systemd.tmpfiles.settings.jobops.${root}.d = {
        user = "root";
        group = "root";
        mode = "0700";
      };
      vpnNamespaces.${vpn}.portMappings = [
        {
          from = port;
          to = port;
          protocol = "tcp";
        }
      ];
      fleet = {
        web.apps.jobops = {
          inherit port;
          address = namespaceAddress;
        };
        oidc.clients.jobops = {
          public = true;
          client_name = "JobOps";
          redirect_uris = [ "https://${hostname}/sso/callback/oidc" ];
        };
      };
    };
}
