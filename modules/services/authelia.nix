{ config, lib, ... }:
let
  inherit (config.flake.modules.nixos) postgresql;
  inherit (config.fleet) domain;
  name = "authelia-main";
  port = 9091;
  credentials = "/run/credentials/${name}.service";
  hostname = "auth.${domain}";
  policyOf = id: client: if client.people == null then "people" else "people-${id}";
  hashes =
    clients:
    map (id: "${id}-client-secret-hash") (lib.attrNames (lib.filterAttrs (_: c: !c.public) clients));
in
{
  flake.checks =
    import ../nix/_host-checks.nix { inherit config lib; } "authelia"
      (nixos: (nixos.config.services.authelia.instances.main or { enable = false; }).enable)
      (
        host: nixos:
        let
          instance = nixos.config.services.authelia.instances.main;
          configs = lib.splitString "," (
            lib.removePrefix "${lib.getExe instance.package} --config "
              nixos.config.systemd.services.${name}.serviceConfig.ExecStart
          );
          oidc = instance.settings.identity_providers.oidc;
          unsafe = lib.filter (
            client:
            client.authorization_policy != policyOf client.client_id (
              nixos.config.fleet.oidc.clients.${client.client_id} or { people = null; }
            )
            || !client.require_pkce
            || client.pkce_challenge_method != "S256"
            || !lib.all (
              uri:
              lib.hasPrefix "https://" uri
              || builtins.match "http://(127[.]0[.]0[.]1|localhost)" uri != null
              || builtins.match "([a-z]+[.][a-z.]+|oc):/.*" uri != null
            ) client.redirect_uris
          ) oidc.clients;
        in
        assert lib.assertMsg (
          nixos.config.systemd.services.${name}.environment.X_AUTHELIA_CONFIG_FILTERS or null == "template"
        ) "authelia-main must run with the template filter, or OIDC client secrets stay literal templates";
        assert lib.assertMsg (unsafe == [ ])
          "OIDC clients must keep their people policy, S256 PKCE and https or app-scheme redirects: ${
            toString (map (client: client.client_id) unsafe)
          }";
        nixos.pkgs.runCommand "authelia-${host}" { } ''
          mkdir credentials
          printf '%064d' 0 > secret
          cp secret credentials/smtp-password
          printf '{"users":{"check":{"displayname":"Check","email":"check@example.org","groups":[],"password":"%s"}}}' \
            "$(${lib.getExe instance.package} crypto hash generate argon2 --password test-only-not-a-credential | ${lib.getExe nixos.pkgs.gawk} '/Digest:/{print $2}')" \
            > credentials/users
          ${lib.getExe nixos.pkgs.openssl} genpkey -algorithm RSA -pkeyopt rsa_keygen_bits:2048 \
            -out credentials/oidcIssuerPrivateKeyFile 2>/dev/null
          ${lib.getExe instance.package} crypto hash generate pbkdf2 --password test-only-not-a-credential \
            | ${lib.getExe nixos.pkgs.gawk} '/Digest:/{print $2}' > hash
          test -s hash
          for file in ${lib.escapeShellArgs (hashes nixos.config.fleet.oidc.clients)}; do
            cp hash "credentials/$file"
          done
          files=()
          for source in ${lib.escapeShellArgs configs}; do
            ${lib.getExe nixos.pkgs.gnused} "s@${credentials}@$PWD/credentials@g" "$source" > "$(basename "$source")"
            files+=("$PWD/$(basename "$source")")
          done
          export X_AUTHELIA_CONFIG_FILTERS=template
          export CREDENTIALS_DIRECTORY=$PWD/credentials
          export AUTHELIA_IDENTITY_VALIDATION_RESET_PASSWORD_JWT_SECRET_FILE=$PWD/secret
          export AUTHELIA_STORAGE_ENCRYPTION_KEY_FILE=$PWD/secret
          export AUTHELIA_IDENTITY_PROVIDERS_OIDC_HMAC_SECRET_FILE=$PWD/secret
          export AUTHELIA_NOTIFIER_SMTP_PASSWORD_FILE=$PWD/credentials/smtp-password
          (IFS=,; ${lib.getExe instance.package} --config "''${files[*]}" validate-config)
          touch $out
        ''
      );

  flake.modules.nixos.base =
    { lib, ... }:
    {
      options.fleet.people = lib.mkOption {
        default = { };
        description = "The people Authelia signs in, by user name; the apps read their groups to decide roles.";
        type = lib.types.attrsOf (
          lib.types.submodule {
            options = {
              displayname = lib.mkOption {
                type = lib.types.str;
                description = "Name shown in the portal and passed to the apps.";
              };
              groups = lib.mkOption {
                type = lib.types.listOf lib.types.str;
                description = "Authelia groups, which the apps map to roles.";
              };
              oidc = lib.mkOption {
                type = lib.types.bool;
                description = "Whether the person may sign in to the OIDC clients, or only to the apps an access_control rule admits them to.";
              };
            };
          }
        );
      };
      options.fleet.oidc.clients = lib.mkOption {
        default = { };
        description = "Authelia OIDC clients keyed by client_id, in Authelia's client schema. A client without `public = true` reads its secret digest from the sops key authelia/ID-client-secret-hash.";
        type = lib.types.attrsOf (
          lib.types.submodule {
            freeformType = lib.types.attrsOf lib.types.anything;
            options.public = lib.mkOption {
              type = lib.types.bool;
              default = false;
              description = "Whether the client authenticates without a secret.";
            };
            options.people = lib.mkOption {
              type = lib.types.nullOr (lib.types.nonEmptyListOf lib.types.str);
              default = null;
              description = "The people the client admits, for an app where everyone who signs in acts as one owner; null admits every person whose `oidc` is true.";
            };
          }
        );
      };
    };

  flake.modules.nixos.authelia =
    { config, lib, ... }:
    let
      inherit (config.fleet) people;
      everyone = lib.attrNames (lib.filterAttrs (_: person: person.oidc) people);
      restricted = lib.filterAttrs (_: client: client.people != null) config.fleet.oidc.clients;
      policies = lib.listToAttrs (
        [ (lib.nameValuePair "people" everyone) ]
        ++ lib.mapAttrsToList (id: client: lib.nameValuePair (policyOf id client) client.people) restricted
      );
      secret = key: {
        key = "authelia/${key}";
        restartUnits = [ "${name}.service" ];
      };
    in
    {
      imports = [ postgresql ];
      assertions = lib.mapAttrsToList (id: client: {
        assertion = lib.all (user: lib.elem user everyone) client.people;
        message = "OIDC client ${id} admits people who are not in fleet.people with oidc = true: ${toString (lib.subtractLists everyone client.people)}";
      }) restricted;
      fleet.people = {
        marcos = {
          displayname = "Marcos Melo";
          oidc = true;
          groups = [
            "opencloudAdmin"
            "jellyfin"
            "jellyfin-admins"
            "grafana-admins"
            "sparkyfitness-admins"
            "mealie-admins"
          ];
        };
        nara = {
          displayname = "Nara";
          oidc = true;
          groups = [
            "opencloudUser"
            "jellyfin"
          ];
        };
      };
      sops = {
        secrets = lib.listToAttrs (
          map (key: lib.nameValuePair "authelia-${key}" (secret key)) (
            [
              "jwt"
              "storage"
              "smtp-password"
              "oidc-hmac"
              "oidc-signing-key"
            ]
            ++ lib.concatMap (user: [
              "${user}-password-hash"
              "${user}-email"
            ]) (lib.attrNames people)
            ++ hashes config.fleet.oidc.clients
          )
        );
        templates.authelia-users = {
          content = builtins.toJSON {
            users = lib.mapAttrs (user: person: {
              inherit (person) displayname groups;
              email = config.sops.placeholder."authelia-${user}-email";
              password = config.sops.placeholder."authelia-${user}-password-hash";
            }) people;
          };
          restartUnits = [ "${name}.service" ];
        };
      };
      services = {
        authelia.instances.main = {
          enable = true;
          secrets = {
            jwtSecretFile = config.sops.secrets.authelia-jwt.path;
            storageEncryptionKeyFile = config.sops.secrets.authelia-storage.path;
            oidcHmacSecretFile = config.sops.secrets.authelia-oidc-hmac.path;
            oidcIssuerPrivateKeyFile = config.sops.secrets.authelia-oidc-signing-key.path;
          };
          environmentVariables.AUTHELIA_NOTIFIER_SMTP_PASSWORD_FILE = "${credentials}/smtp-password";
          settings = {
            server.address = "tcp://127.0.0.1:${toString port}/";
            log.level = "warn";
            ntp.disable_startup_check = true;
            default_2fa_method = "webauthn";
            identity_validation.elevated_session = {
              require_second_factor = true;
              skip_second_factor = true;
            };
            regulation = {
              modes = [ "ip" ];
              find_time = "10m";
              ban_time = "1h";
            };
            totp.issuer = domain;
            webauthn = {
              display_name = domain;
              selection_criteria.user_verification = "required";
            };
            authentication_backend = {
              file.path = "${credentials}/users";
              password_reset.disable = true;
              password_change.disable = true;
            };
            access_control = {
              default_policy = "deny";
              rules = [
                {
                  domain = [ hostname ];
                  policy = "two_factor";
                }
              ];
            };
            identity_providers.oidc = {
              lifespans.custom.sync.refresh_token = "6M";
              cors = {
                endpoints = [
                  "authorization"
                  "token"
                  "revocation"
                  "introspection"
                  "userinfo"
                ];
                allowed_origins_from_client_redirect_uris = true;
              };
              authorization_policies = lib.mapAttrs (_: users: {
                default_policy = "deny";
                rules = [
                  {
                    policy = "two_factor";
                    subject = map (user: "user:${user}") users;
                  }
                ];
              }) policies;
              clients = lib.mapAttrsToList (
                client_id: client:
                lib.mergeAttrsList [
                  {
                    inherit client_id;
                    authorization_policy = policyOf client_id client;
                    pre_configured_consent_duration = "1y";
                    require_pkce = true;
                    pkce_challenge_method = "S256";
                    scopes = [
                      "openid"
                      "profile"
                      "email"
                    ];
                  }
                  (lib.optionalAttrs client.public {
                    public = true;
                    token_endpoint_auth_method = "none";
                  })
                  (lib.optionalAttrs (!client.public) {
                    client_secret = ''{{ secret "${credentials}/${client_id}-client-secret-hash" | trim }}'';
                  })
                  (removeAttrs client [
                    "public"
                    "people"
                  ])
                ]
              ) config.fleet.oidc.clients;
            };
            session = {
              name = "__Secure-authelia_session";
              remember_me = -1;
              inactivity = "12h";
              expiration = "12h";
              cookies = [
                {
                  inherit domain;
                  authelia_url = "https://${hostname}";
                }
              ];
            };
            storage.postgres = {
              address = "unix:///run/postgresql";
              database = name;
              username = name;
            };
            notifier.disable_startup_check = true;
            notifier.smtp = {
              address = "submissions://disroot.org:465";
              username = "kof@disroot.org";
              sender = "Authelia <kof@disroot.org>";
            };
          };
        };
        postgresql = {
          ensureDatabases = [ name ];
          ensureUsers = [
            {
              inherit name;
              ensureDBOwnership = true;
            }
          ];
        };
      };
      fleet.alerts."Authelia mail failing" = {
        datasource = "loki";
        expr = "sum(count_over_time({host=\"${config.networking.hostName}\", unit=\"authelia-main.service\"} |= `\"level\":\"error\"` |~ `(?i)smtp|notif|mail` [10m]))";
        for = "0s";
        summary = "Authelia logged an error about sending mail; identity checks for new devices do not arrive until its SMTP account works";
      };
      fleet.web.apps.auth.port = port;
      systemd.services.${name} = {
        requires = [ "postgresql.target" ];
        after = [ "postgresql.target" ];
        serviceConfig.LoadCredential = [
          "smtp-password:${config.sops.secrets.authelia-smtp-password.path}"
          "users:${config.sops.templates.authelia-users.path}"
        ]
        ++ map (file: "${file}:${config.sops.secrets."authelia-${file}".path}") (
          hashes config.fleet.oidc.clients
        );
      };
    };
}
