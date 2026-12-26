{ config, lib, ... }:
let
  inherit (config.fleet) domain;
  port = 9200;
  root = "/srv/opencloud";
  hostname = "cloud.${domain}";
  scopes = [
    "openid"
    "offline_access"
    "groups"
    "profile"
    "email"
  ];
  clients = {
    web = [
      "https://${hostname}/"
      "https://${hostname}/oidc-callback.html"
      "https://${hostname}/oidc-silent-redirect.html"
    ];
    OpenCloudDesktop = [
      "http://127.0.0.1"
      "http://localhost"
    ];
    OpenCloudAndroid = [ "oc://android.opencloud.eu" ];
    OpenCloudIOS = [
      "oc://ios.opencloud.eu"
      "oc.ios://ios.opencloud.eu"
    ];
  };
in
{
  flake.modules.homeManager.desktop =
    { pkgs, ... }:
    {
      home.packages = [ pkgs.opencloud-desktop ];
      # shortcut: owns the entry the client's own start-on-login writes with its unwrapped binary, which finds no QML modules; drop when nixpkgs patches that path
      xdg.configFile."autostart/OpenCloud.desktop".text = ''
        [Desktop Entry]
        Type=Application
        Name=OpenCloud
        Exec=${pkgs.opencloud-desktop}/bin/opencloud
      '';
    };

  flake.modules.nixos.opencloud =
    { pkgs, ... }:
    {
      # the ids that own tank/opencloud, allocated by the first install
      users.users.opencloud.uid = 995;
      users.groups.opencloud.gid = 995;
      services.opencloud = {
        enable = true;
        package = pkgs.opencloud-production;
        address = "127.0.0.1";
        inherit port;
        url = "https://${hostname}";
        stateDir = root;
        environment = lib.mkMerge [
          {
            OC_INSECURE = "false";
            PROXY_TLS = "false";
            OC_CONFIG_DIR = "${root}/config";
            OC_OIDC_ISSUER = "https://auth.${domain}";
            OC_EXCLUDE_RUN_SERVICES = "idp";
            PROXY_ENABLE_APP_AUTH = "true";
            PROXY_OIDC_ACCESS_TOKEN_VERIFY_METHOD = "jwt";
            PROXY_OIDC_REWRITE_WELLKNOWN = "true";
            PROXY_AUTOPROVISION_ACCOUNTS = "true";
            PROXY_AUTOPROVISION_CLAIM_USERNAME = "preferred_username";
            PROXY_AUTOPROVISION_CLAIM_EMAIL = "email";
            PROXY_AUTOPROVISION_CLAIM_DISPLAYNAME = "name";
            PROXY_AUTOPROVISION_CLAIM_GROUPS = "groups";
            PROXY_ROLE_ASSIGNMENT_DRIVER = "oidc";
            PROXY_ROLE_ASSIGNMENT_OIDC_CLAIM = "groups";
            GRAPH_ASSIGN_DEFAULT_USER_ROLE = "false";
            WEB_OIDC_SCOPE = toString scopes;
            PROXY_CSP_CONFIG_FILE_LOCATION = toString (
              pkgs.writeText "opencloud-csp.yaml" (
                builtins.toJSON {
                  directives = lib.genAttrs [ "connect-src" "frame-src" "script-src" ] (_: [
                    "https://auth.${domain}/"
                  ]);
                }
              )
            );
          }
          (lib.genAttrs' [ "WEB" "DESKTOP" "ANDROID" "IOS" ] (
            client: lib.nameValuePair "WEBFINGER_${client}_OIDC_CLIENT_SCOPES" (toString scopes)
          ))
        ];
      };
      fleet = {
        # shortcut: the internal services' ports as OpenCloud listened on them (`ss -ltnp`), add a new one when an upgrade adds a service
        loopbackGuards.opencloud-services = {
          ports = [
            9100
            9104
            9110
            9114
            9115
            9119
            9120
            9124
            9135
            9139
            9140
            9141
            9142
            9143
            9144
            9145
            9146
            9147
            9150
            9151
            9154
            9156
            9157
            9158
            9159
            9160
            9161
            9164
            9165
            9166
            9167
            9178
            9179
            9185
            9186
            9189
            9190
            9191
            9194
            9195
            9197
            9198
            9199
            9205
            9210
            9214
            9215
            9216
            9217
            9220
            9224
            9233
            9234
            9236
            9239
            9242
            9243
            9245
            9246
            9247
            9250
            9255
            9260
            9270
            9274
            9275
            9279
            9280
            9281
            9282
          ];
          users = [ "opencloud" ];
        };
        web.apps.cloud = {
          inherit port;
          localClients = [ "opencloud" ];
          denied = [
            "method POST PATCH DELETE\n  path /graph/v1.0/users /graph/v1.0/users/* /graph/v1.0/groups /graph/v1.0/groups/* /graph/v1.0/education /graph/v1.0/education/*"
            "path /api/v0/settings/assignments-add /api/v0/settings/assignments-remove /admin-settings /admin-settings/*"
          ];
        };
        oidc.clients = lib.mapAttrs (
          id: redirect_uris:
          lib.mkMerge [
            {
              public = true;
              client_name = "OpenCloud";
              inherit redirect_uris scopes;
              response_types = [ "code" ];
              grant_types = [
                "authorization_code"
                "refresh_token"
              ];
              access_token_signed_response_alg = "RS256";
              userinfo_signed_response_alg = "none";
            }
            (lib.mkIf (id != "web") { lifespan = "sync"; })
          ]
        ) clients;
      };
      systemd.services = {
        opencloud-init-config = {
          unitConfig.RequiresMountsFor = root;
          serviceConfig = {
            ExecStartPre = [
              "+${pkgs.coreutils}/bin/install -d -o opencloud -g opencloud -m 0750 ${root} ${root}/config ${root}/idm"
            ];
            ReadWritePaths = [ root ];
          };
        };
        opencloud = {
          requires = [ "opencloud-init-config.service" ];
          unitConfig.RequiresMountsFor = root;
        };
      };
    };
}
