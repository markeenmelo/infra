{ config, ... }:
let
  inherit (config.flake.modules.nixos) postgresql;
  inherit (config.fleet) domain;
  name = "forgejo";
  port = 3300;
  sshPort = 2222;
  root = "/srv/forgejo";
  hostname = "git.${domain}";
  admins = "forgejo-admins";
in
{
  flake.modules.nixos.forgejo =
    {
      config,
      lib,
      pkgs,
      ...
    }:
    let
      cfg = config.services.forgejo;
      oauth = lib.escapeShellArgs [
        "--name"
        "authelia"
        "--provider"
        "openidConnect"
        "--key"
        name
        "--auto-discover-url"
        "https://auth.${domain}/.well-known/openid-configuration"
        "--scopes"
        "openid"
        "--scopes"
        "email"
        "--scopes"
        "profile"
        "--scopes"
        "groups"
        "--group-claim-name"
        "groups"
        "--required-claim-name"
        "groups"
        "--required-claim-value"
        admins
        "--admin-group"
        admins
        "--skip-local-2fa"
      ];
    in
    {
      imports = [ postgresql ];
      users.users.${name}.uid = 362;
      users.groups.${name}.gid = 362;
      sops.secrets."${name}-oidc-client-secret" = {
        key = "${name}/oidc-client-secret";
        restartUnits = [ "${name}.service" ];
      };
      services.forgejo = {
        enable = true;
        package = pkgs.forgejo;
        stateDir = root;
        database = {
          type = "postgres";
          createDatabase = true;
        };
        settings = {
          server = {
            DOMAIN = hostname;
            ROOT_URL = "https://${hostname}/";
            HTTP_ADDR = "127.0.0.1";
            HTTP_PORT = port;
            START_SSH_SERVER = true;
            BUILTIN_SSH_SERVER_USER = "git";
            SSH_DOMAIN = hostname;
            SSH_PORT = sshPort;
            SSH_LISTEN_PORT = sshPort;
          };
          service = {
            REQUIRE_SIGNIN_VIEW = true;
            DISABLE_REGISTRATION = false;
            ALLOW_ONLY_EXTERNAL_REGISTRATION = true;
            SHOW_REGISTRATION_BUTTON = false;
            ENABLE_INTERNAL_SIGNIN = false;
          };
          oauth2_client = {
            ENABLE_AUTO_REGISTRATION = true;
            USERNAME = "preferred_username";
          };
          openid = {
            ENABLE_OPENID_SIGNIN = false;
            ENABLE_OPENID_SIGNUP = false;
          };
          session.COOKIE_SECURE = true;
          mailer.ENABLED = false;
        };
      };
      systemd.services."${name}-layout" = {
        description = "Lay out and own Forgejo's datasets once they are mounted";
        requiredBy = [ "${name}-secrets.service" ];
        before = [ "${name}-secrets.service" ];
        unitConfig.RequiresMountsFor = [
          root
          cfg.repositoryRoot
        ];
        serviceConfig = {
          Type = "oneshot";
          RemainAfterExit = true;
          ExecStart = "${lib.getExe' config.systemd.package "systemd-tmpfiles"} --create --prefix=${root}";
        };
      };
      systemd.services."${name}-secrets".unitConfig.RequiresMountsFor = [
        root
        cfg.repositoryRoot
      ];
      systemd.services.${name} = {
        wants = [
          "authelia-main.service"
          "caddy.service"
        ];
        after = [
          "authelia-main.service"
          "caddy.service"
        ];
        unitConfig.RequiresMountsFor = [
          root
          cfg.repositoryRoot
        ];
        serviceConfig.LoadCredential = [
          "oidc-client-secret:${config.sops.secrets."${name}-oidc-client-secret".path}"
        ];
        # shortcut: the client secret is in forgejo's argv while the CLI runs, run the CLI only when the source's settings or secret change
        preStart = lib.mkAfter ''
          secret=$(cat "$CREDENTIALS_DIRECTORY/oidc-client-secret")
          id=$(${lib.getExe cfg.package} admin auth list | while read -r source label _; do [ "$label" != authelia ] || echo "$source"; done)
          if [ -n "$id" ]; then
            ${lib.getExe cfg.package} admin auth update-oauth --id "$id" ${oauth} --secret "$secret" ||
              echo "forgejo: updating the authelia source failed, keeping it as it was" >&2
          else
            ${lib.getExe cfg.package} admin auth add-oauth ${oauth} --secret "$secret" ||
              echo "forgejo: adding the authelia source failed, retrying on the next start" >&2
          fi
        '';
      };
      networking.hosts."127.0.0.1" = [ hostname ];
      networking.firewall.interfaces.${config.services.tailscale.interfaceName}.allowedTCPPorts = [
        sshPort
      ];
      fleet = {
        people.marcos.groups = [ admins ];
        web.apps.git = { inherit port; };
        oidc.clients.${name} = {
          client_name = "Forgejo";
          token_endpoint_auth_method = "client_secret_basic";
          redirect_uris = [ "https://${hostname}/user/oauth2/authelia/callback" ];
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
