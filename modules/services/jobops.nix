{ config, inputs, ... }:
let
  inherit (config.fleet) domain;
  port = 3003;
  root = "/srv/jobops";
  dataDir = "/app/data";
  cacheDir = "/var/cache/jobops";
  uid = 372;
  hostname = "jobops.${domain}";
in
{
  flake.modules.nixos.jobops =
    {
      config,
      lib,
      pkgs,
      ...
    }:
    let
      vpn = config.nixflix.vpn.namespace;
      inherit (config.vpnNamespaces.${vpn}) namespaceAddress bridgeAddress;
      claude = import ./_claude-sealed.nix pkgs;
      camoufox = pkgs.callPackage ../../pkgs/camoufox.nix { src = inputs.camoufox; };
      package = pkgs.callPackage ../../pkgs/jobops.nix {
        src = inputs.job-ops;
        inherit camoufox;
      };
      app = "${package}/share/jobops";
      tsx = "${lib.getExe pkgs.nodejs_22} ${app}/node_modules/tsx/dist/cli.mjs";
      python = pkgs.python3.withPackages (ps: [ ps.python-jobspy ]);
      tools = [
        claude.package
        pkgs.bash
        pkgs.coreutils
        pkgs.findutils
        pkgs.nodejs_22
        pkgs.procps
        pkgs.python3Packages.websockify
        pkgs.typst
        pkgs.x11vnc
        pkgs.xorg-server
      ];
      caBundle = "${pkgs.cacert}/etc/ssl/certs/ca-bundle.crt";
    in
    {
      assertions = [
        {
          assertion = config.networking.nftables.tables ? arr;
          message = "jobops runs in the arr apps' PIA namespace and relies on the arr nftables table to confine it: import arr on the same host.";
        }
      ];
      nixpkgs.config.allowUnfreePackages = [ "claude-code" ];
      users = {
        users.jobops = {
          isSystemUser = true;
          group = "jobops";
          inherit uid;
        };
        groups.jobops.gid = uid;
      };
      systemd.services.jobops-data = {
        description = "Give the JobOps data directory to its account";
        unitConfig.RequiresMountsFor = root;
        serviceConfig = {
          Type = "oneshot";
          ExecStart = "${lib.getExe' config.systemd.package "systemd-tmpfiles"} --create --prefix=${root}";
        };
      };
      systemd.services.jobops = {
        description = "JobOps job search tracker";
        wantedBy = [ "multi-user.target" ];
        requires = [ "jobops-data.service" ];
        after = [ "jobops-data.service" ];
        vpnConfinement = {
          enable = true;
          vpnNamespace = vpn;
        };
        unitConfig.RequiresMountsFor = root;
        path = tools;
        environment = {
          TZ = config.time.timeZone;
          TZDIR = "${pkgs.tzdata}/share/zoneinfo";
          NODE_ENV = "production";
          PORT = toString port;
          DATA_DIR = dataDir;
          HOME = cacheDir;
          XDG_CACHE_HOME = cacheDir;
          SSL_CERT_FILE = caBundle;
          npm_config_update_notifier = "false";
          PYTHON_PATH = lib.getExe python;
          CAMOUFOX_EXECUTABLE_PATH = "${camoufox}/lib/camoufox/camoufox-bin";
          TECTONIC_BIN = lib.getExe package.latex;
          DISPLAY = ":99";
          JOBOPS_PUBLIC_BASE_URL = "https://${hostname}";
          JOBOPS_DISABLE_ANALYTICS = "true";
          SSO_OIDC_ISSUER_URL = "https://auth.${domain}";
          SSO_OIDC_CLIENT_ID = "jobops";
          SSO_OIDC_DISPLAY_NAME = "Authelia";
          LLM_PROVIDER = "claude_cli";
          DISABLE_UPDATES = "1";
          DISABLE_AUTOUPDATER = "1";
        };
        confinement = {
          enable = true;
          packages = tools ++ [
            camoufox
            package.latex
            pkgs.cacert
            pkgs.tzdata
            python
          ];
        };
        serviceConfig = lib.mkMerge [
          (import ./_sandboxed-service.nix)
          {
            User = "jobops";
            WorkingDirectory = "${app}/orchestrator";
            ExecStartPre = "${tsx} src/server/db/migrate.ts";
            ExecStart = "${tsx} src/server/index.ts";
            EnvironmentFile = config.sops.templates."jobops.env".path;
            CacheDirectory = "jobops";
            CacheDirectoryMode = "0700";
            BindPaths = [ "${root}:${dataDir}" ];
            BindReadOnlyPaths = [
              "${pkgs.writeText "jobops-hosts" ''
                127.0.0.1 localhost
                ::1 localhost
                ${bridgeAddress} auth.${domain}
              ''}:/etc/hosts"
              "${pkgs.writeText "nsswitch.conf" "hosts: files dns\n"}:/etc/nsswitch.conf"
              "${caBundle}:/etc/ssl/certs/ca-certificates.crt"
              "${pkgs.coreutils}/bin/env:/usr/bin/env"
              "${pkgs.novnc}/share/webapps/novnc:/usr/share/novnc"
              "${claude.policy}:/etc/claude-code/managed-settings.json"
            ];
            TemporaryFileSystem = map (extractor: "${app}/extractors/${extractor}/storage:mode=1777") [
              "adzuna"
              "gradcracker"
              "jobspy"
            ];
            InaccessiblePaths = lib.mkForce [
              "-+/run/confinement/%n"
              "-/run/nscd"
              "-/run/resolvconf"
            ];
            NoNewPrivileges = true;
            SystemCallFilter = lib.mkAfter [ "@setuid" ];
            SystemCallErrorNumber = "EPERM";
            SuccessExitStatus = [ 143 ];
            Restart = "on-failure";
          }
        ];
      };
      systemd.tmpfiles.settings.jobops.${root} = lib.genAttrs [ "d" "Z" ] (type: {
        user = "jobops";
        group = "jobops";
        mode = if type == "d" then "0700" else "-";
      });
      sops = {
        secrets.jobops-claude-token = {
          key = "agents/claude-token";
          sopsFile = ../../secrets/shared/agents.yaml;
        };
        templates."jobops.env" = {
          content = "CLAUDE_CODE_OAUTH_TOKEN=${config.sops.placeholder.jobops-claude-token}";
          restartUnits = [ "jobops.service" ];
        };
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
