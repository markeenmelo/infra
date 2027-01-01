{ config, ... }:
let
  inherit (config.flake.modules.nixos) postgresql;
  inherit (config.fleet) domain;
  port = 8080;
  user = "miniflux";
  uid = 370;
  hostname = "news.${domain}";
in
{
  flake.modules.nixos.miniflux =
    { config, ... }:
    {
      imports = [ postgresql ];
      users.users.${user} = {
        isSystemUser = true;
        group = user;
        inherit uid;
      };
      users.groups.${user}.gid = uid;
      sops.secrets.miniflux-oidc-client-secret = {
        key = "miniflux/oidc-client-secret";
        restartUnits = [ "miniflux.service" ];
      };
      services.miniflux = {
        enable = true;
        config = {
          CREATE_ADMIN = false;
          DISABLE_LOCAL_AUTH = "1";
          LISTEN_ADDR = "127.0.0.1:${toString port}";
          BASE_URL = "https://${hostname}/";
          OAUTH2_PROVIDER = "oidc";
          OAUTH2_CLIENT_ID = "miniflux";
          OAUTH2_CLIENT_SECRET_FILE = "/run/credentials/miniflux.service/oidc-client-secret";
          OAUTH2_REDIRECT_URL = "https://${hostname}/oauth2/oidc/callback";
          OAUTH2_OIDC_DISCOVERY_ENDPOINT = "https://auth.${domain}";
          OAUTH2_OIDC_PROVIDER_NAME = "Authelia";
        };
      };
      systemd.services.miniflux = {
        wants = [
          "authelia-main.service"
          "caddy.service"
        ];
        after = [
          "authelia-main.service"
          "caddy.service"
        ];
        serviceConfig.LoadCredential = [
          "oidc-client-secret:${config.sops.secrets.miniflux-oidc-client-secret.path}"
        ];
      };
      fleet = {
        web.apps.news = { inherit port; };
        oidc.clients.miniflux = {
          client_name = "Miniflux";
          token_endpoint_auth_method = "client_secret_basic";
          redirect_uris = [ "https://${hostname}/oauth2/oidc/callback" ];
        };
      };
    };
}
