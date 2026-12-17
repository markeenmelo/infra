{ config, ... }:
let
  inherit (config.fleet) domain;
  port = 5006;
  hostname = "budget.${domain}";
  discoveryURL = "https://auth.${domain}/.well-known/openid-configuration";
in
{
  flake.modules.nixos.actual =
    {
      config,
      lib,
      pkgs,
      ...
    }:
    {
      services.actual = {
        enable = true;
        settings = {
          hostname = "127.0.0.1";
          inherit port;
          loginMethod = "openid";
          allowedLoginMethods = [ "openid" ];
          trustedProxies = [ "127.0.0.1/32" ];
          openId = {
            inherit discoveryURL;
            client_id = "actual";
            client_secret._secret = "/run/credentials/actual.service/oidc-client-secret";
            server_hostname = "https://${hostname}";
          };
        };
      };
      systemd.services.actual = {
        wants = [
          "authelia-main.service"
          "caddy.service"
        ];
        after = [
          "authelia-main.service"
          "caddy.service"
        ];
        serviceConfig = {
          LoadCredential = [ "oidc-client-secret:${config.sops.secrets.actual-oidc-client-secret.path}" ];
          ExecStartPre = [
            "${lib.getExe pkgs.curl} --fail --silent --show-error --output /dev/null --max-time 10 --retry 5 --retry-all-errors ${discoveryURL}"
          ];
        };
      };
      sops.secrets.actual-oidc-client-secret = {
        key = "actual/oidc-client-secret";
        restartUnits = [ "actual.service" ];
      };
      preservation.preserveAt."/persist".directories = [
        {
          directory = "/var/lib/private/actual";
          configureParent = true;
          parent.mode = "0700";
        }
      ];
      fleet = {
        web.apps.budget = {
          inherit port;
          blocked = [ "path /account/bootstrap*" ];
        };
        loopbackGuards.actual = {
          ports = [ port ];
          users = [ config.services.caddy.user ];
        };
        oidc.clients.actual = {
          client_name = "Actual";
          people = [ "marcos" ];
          token_endpoint_auth_method = "client_secret_basic";
          redirect_uris = [ "https://${hostname}/openid/callback" ];
        };
      };
    };
}
