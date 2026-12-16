{ config, ... }:
let
  inherit (config.flake.modules.nixos) postgresql;
  inherit (config.fleet) domain;
  port = 9000;
  hostname = "recipes.${domain}";
in
{
  flake.modules.nixos.mealie =
    { config, ... }:
    {
      imports = [ postgresql ];
      services.mealie = {
        enable = true;
        listenAddress = "127.0.0.1";
        inherit port;
        database.createLocally = true;
        credentialsFile = config.sops.templates."mealie.env".path;
        settings = {
          TZ = config.time.timeZone;
          BASE_URL = "https://${hostname}";
          ALLOW_SIGNUP = "false";
          ALLOW_PASSWORD_LOGIN = "false";
          SECURITY_MAX_LOGIN_ATTEMPTS = "0";
          OIDC_AUTH_ENABLED = "true";
          OIDC_CONFIGURATION_URL = "https://auth.${domain}/.well-known/openid-configuration";
          OIDC_CLIENT_ID = "mealie";
          OIDC_PROVIDER_NAME = "Authelia";
          OIDC_AUTO_REDIRECT = "true";
          OIDC_ADMIN_GROUP = "mealie-admins";
        };
      };
      systemd.services.mealie = {
        wants = [
          "authelia-main.service"
          "caddy.service"
        ];
        after = [
          "authelia-main.service"
          "caddy.service"
        ];
      };
      sops = {
        secrets.mealie-oidc-client-secret = {
          key = "mealie/oidc-client-secret";
          restartUnits = [ "mealie.service" ];
        };
        templates."mealie.env" = {
          content = "OIDC_CLIENT_SECRET=${config.sops.placeholder.mealie-oidc-client-secret}";
          restartUnits = [ "mealie.service" ];
        };
      };
      preservation.preserveAt."/persist".directories = [
        {
          directory = "/var/lib/private/mealie";
          configureParent = true;
          parent.mode = "0700";
        }
      ];
      fleet = {
        web.apps.recipes = { inherit port; };
        loopbackGuards.mealie = {
          ports = [ port ];
          users = [ config.services.caddy.user ];
        };
        oidc.clients.mealie = {
          client_name = "Mealie";
          token_endpoint_auth_method = "client_secret_basic";
          redirect_uris = [ "https://${hostname}/login" ];
          scopes = [
            "openid"
            "profile"
            "email"
            "groups"
          ];
        };
      };
    };
}
