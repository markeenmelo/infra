{ config, lib, ... }:
let
  inherit (config.flake.modules.nixos) postgresql;
  inherit (config.fleet) domain;
  name = "authelia-main";
  port = 9091;
  credentials = "/run/credentials/${name}.service";
  hostname = "auth.${domain}";
  everyone = {
    people = null;
    passwordOnly = [ ];
  };
  policyOf =
    id: client:
    if { inherit (client) people passwordOnly; } == everyone then "people" else "people-${id}";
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
            client.authorization_policy
            != policyOf client.client_id (nixos.config.fleet.oidc.clients.${client.client_id} or everyone)
            || (
              (!(client.require_pkce or false) || (client.pkce_challenge_method or null) != "S256")
              && (nixos.config.fleet.oidc.clients.${client.client_id} or { pkce = true; }).pkce
            )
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
          "OIDC clients must keep their people policy, S256 PKCE (unless declared with pkce = false) and https or app-scheme redirects: ${
            toString (map (client: client.client_id) unsafe)
          }";
        nixos.pkgs.runCommand "authelia-${host}" { } ''
          mkdir credentials
          printf '%064d' 0 > secret
          cp secret credentials/smtp-password
          cp secret credentials/ldap-password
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
          export AUTHELIA_AUTHENTICATION_BACKEND_LDAP_PASSWORD_FILE=$PWD/credentials/ldap-password
          (IFS=,; ${lib.getExe instance.package} --config "''${files[*]}" validate-config)
          ${lib.optionalString (nixos.config.fleet.web.apps ? podcasts) ''
            policy() {
              result=$(IFS=,; ${lib.getExe instance.package} --config "''${files[*]}" access-control check-policy \
                --method "$2" --url "https://podcasts.${domain}$3" --ip 100.64.0.9 2>&1)
              grep -qF "The policy '$1' from rule" <<< "$result" || { echo "$2 $3 is not $1: $result"; exit 1; }
            }
            for path in '/show?key=k' /episodes/show/abcdef012345-v2.mp3 /episodes/show/abcdef012345/chapters.json \
              /show/cover-minuspod-ab.jpg /api/v1/feeds/show/artwork; do
              policy bypass GET "$path"
            done
            for path in / /ui/ /api/v1/settings //api/v1/settings /%61pi/v1/settings \
              /episodes/a/../../api/v1/settings /episodes/a/..%2f..%2fapi/v1/settings; do
              policy two_factor GET "$path"
            done
            policy two_factor POST /show
            policy two_factor POST /api/v1/feeds/show/artwork
          ''}
          touch $out
        ''
      );

  flake.modules.nixos.base =
    { lib, ... }:
    {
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
            options.pkce = lib.mkOption {
              type = lib.types.bool;
              default = true;
              description = "Whether the client must send S256 PKCE; false only for a confidential app that cannot.";
            };
            options.people = lib.mkOption {
              type = lib.types.nullOr (lib.types.nonEmptyListOf lib.types.str);
              default = null;
              description = "The people the client admits, for an app where everyone who signs in acts as one owner; null admits every member of the lldap group `people`.";
            };
            options.passwordOnly = lib.mkOption {
              type = lib.types.listOf lib.types.str;
              default = [ ];
              description = "People the client admits besides those, without a second factor, for a child who has none.";
            };
          }
        );
      };
    };

  flake.modules.nixos.authelia =
    { config, lib, ... }:
    let
      directory = config.services.lldap.settings;
      users = map (user: "user:${user}");
      rulesOf =
        client:
        [
          {
            policy = "two_factor";
            subject = if client.people == null then [ "group:people" ] else users client.people;
          }
        ]
        ++ lib.optional (client.passwordOnly != [ ]) {
          policy = "one_factor";
          subject = users client.passwordOnly;
        };
      policies = lib.listToAttrs (
        [ (lib.nameValuePair "people" (rulesOf everyone)) ]
        ++ lib.mapAttrsToList (
          id: client: lib.nameValuePair (policyOf id client) (rulesOf client)
        ) config.fleet.oidc.clients
      );
      secret = key: {
        key = "authelia/${key}";
        restartUnits = [ "${name}.service" ];
      };
    in
    {
      imports = [ postgresql ];
      assertions = lib.mapAttrsToList (id: client: {
        assertion = client.pkce || !client.public;
        message = "OIDC client ${id} has neither a secret nor PKCE, so a stolen code would be enough to sign in.";
      }) config.fleet.oidc.clients;
      sops.secrets = lib.listToAttrs (
        map (key: lib.nameValuePair "authelia-${key}" (secret key)) (
          [
            "jwt"
            "storage"
            "smtp-password"
            "ldap-password"
            "oidc-hmac"
            "oidc-signing-key"
          ]
          ++ hashes config.fleet.oidc.clients
        )
      );
      services = {
        authelia.instances.main = {
          enable = true;
          secrets = {
            jwtSecretFile = config.sops.secrets.authelia-jwt.path;
            storageEncryptionKeyFile = config.sops.secrets.authelia-storage.path;
            oidcHmacSecretFile = config.sops.secrets.authelia-oidc-hmac.path;
            oidcIssuerPrivateKeyFile = config.sops.secrets.authelia-oidc-signing-key.path;
          };
          environmentVariables = {
            AUTHELIA_AUTHENTICATION_BACKEND_LDAP_PASSWORD_FILE = "${credentials}/ldap-password";
            AUTHELIA_NOTIFIER_SMTP_PASSWORD_FILE = "${credentials}/smtp-password";
          };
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
              ldap = {
                implementation = "lldap";
                address = "ldap://${directory.ldap_host}:${toString directory.ldap_port}";
                base_dn = directory.ldap_base_dn;
                user = "uid=authelia,ou=people,${directory.ldap_base_dn}";
                users_filter = "(&({username_attribute}={input})(objectClass=person))";
              };
              password_reset.disable = true;
            };
            password_policy.zxcvbn.enabled = true;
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
              authorization_policies = lib.mapAttrs (_: rules: {
                default_policy = "deny";
                inherit rules;
              }) policies;
              clients = lib.mapAttrsToList (
                client_id: client:
                lib.mergeAttrsList [
                  {
                    inherit client_id;
                    authorization_policy = policyOf client_id client;
                    pre_configured_consent_duration = "1y";
                    scopes = [
                      "openid"
                      "profile"
                      "email"
                    ];
                  }
                  (lib.optionalAttrs client.pkce {
                    require_pkce = true;
                    pkce_challenge_method = "S256";
                  })
                  (lib.optionalAttrs client.public {
                    public = true;
                    token_endpoint_auth_method = "none";
                  })
                  (lib.optionalAttrs (!client.public) {
                    client_secret = ''{{ secret "${credentials}/${client_id}-client-secret-hash" | trim }}'';
                  })
                  (removeAttrs client [
                    "public"
                    "pkce"
                    "people"
                    "passwordOnly"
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
      users.users.${name}.uid = 999;
      fleet.loopbackGuards.lldap.users = [ name ];
      fleet.web.apps.auth.port = port;
      systemd.services.${name} = {
        requires = [ "postgresql.target" ];
        after = [
          "lldap.service"
          "postgresql.target"
        ];
        serviceConfig.LoadCredential = [
          "smtp-password:${config.sops.secrets.authelia-smtp-password.path}"
          "ldap-password:${config.sops.secrets.authelia-ldap-password.path}"
        ]
        ++ map (file: "${file}:${config.sops.secrets."authelia-${file}".path}") (
          hashes config.fleet.oidc.clients
        );
      };
    };
}
