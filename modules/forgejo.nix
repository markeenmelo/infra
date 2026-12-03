{ config, lib, ... }:
let
  inherit (config.flake.modules.nixos) postgresql;
  inherit (config.fleet) domain;
  name = "forgejo";
  port = 3300;
  sshPort = 2222;
  root = "/srv/forgejo";
  hostname = "git.${domain}";
  admins = "forgejo-admins";
  operator = "marcos";
  repository = "${operator}/infra";
  mirror = {
    remote_address = "https://github.com/markeenmelo/infra.git";
    remote_username = "markeenmelo";
    interval = "8h";
    sync_on_commit = true;
    use_ssh = false;
    branch_filter = "main";
  };
  checks = {
    guard = "guard / guard (pull_request_target)";
    eval = "check / eval (pull_request)";
    linux = "check / linux (pull_request)";
    review = "review / claude-code (pull_request)";
  };
  owned = [
    ".github/**"
    ".forgejo/**"
    "CLAUDE.md"
    "AGENTS.md"
    ".claude/{[!s]**,s,s[!k]**,sk,sk[!i]**,ski,ski[!l]**,skil,skil[!l]**,skill,skill[!s]**,skills,skills[!/]**}"
    ".mcp.json"
    ".envrc"
    "flake.nix"
    "flake.lock"
    ".tack/**"
    "pkgs/**"
    ".sops.yaml"
    "secrets/**"
    "opentofu/**"
    "assets/trust.json"
    "modules/*trust.*"
    "modules/{pins,secrets,opentofu,agents,forgejo,forgejo-runner,claude,deploy,install,access,ssh,tailscale,builder,unlock,_operator-key,_guest,hermes,_hermes,base,server,prebuild,niks3,github-token,dev-shell}.nix"
  ];
  rule =
    branch: overrides:
    lib.mergeAttrsList [
      {
        approvals_whitelist_teams = [ ];
        approvals_whitelist_username = [ ];
        block_on_official_review_requests = false;
        block_on_outdated_branch = false;
        enable_approvals_whitelist = false;
        enable_merge_whitelist = false;
        ignore_stale_approvals = false;
        merge_whitelist_teams = [ ];
        merge_whitelist_usernames = [ ];
        protected_file_patterns = "";
        push_whitelist_deploy_keys = false;
        push_whitelist_teams = [ ];
        push_whitelist_usernames = [ ];
        require_signed_commits = false;
        required_approvals = 0;
        status_check_contexts = [ ];
        unprotected_file_patterns = "";
      }
      {
        rule_name = branch;
        enable_push = false;
        enable_push_whitelist = false;
        enable_status_check = true;
        block_on_rejected_reviews = true;
        dismiss_stale_approvals = true;
        apply_to_admins = true;
      }
      overrides
    ];
  protections = {
    main = rule "main" {
      required_approvals = 1;
      enable_approvals_whitelist = true;
      approvals_whitelist_username = [ operator ];
      enable_merge_whitelist = true;
      merge_whitelist_usernames = [ operator ];
      status_check_contexts = [
        checks.guard
        checks.eval
        checks.linux
        checks.review
      ];
    };
    dev = rule "dev" {
      protected_file_patterns = lib.concatStringsSep ";" owned;
      status_check_contexts = [
        checks.guard
        checks.eval
        checks.review
      ];
    };
  };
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
      sops.secrets."${name}-github-mirror-token" = {
        key = "${name}/github-mirror-token";
        restartUnits = [ "${name}-config.timer" ];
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
          "git.config" = {
            "diff.renames" = false;
            "merge.renames" = true;
          };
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
      systemd.services."${name}-config" = {
        description = "Apply Forgejo's branch protection and settings through its API, with a token that lives while this runs";
        requires = [ "${name}.service" ];
        after = [ "${name}.service" ];
        path = [
          cfg.package
          pkgs.curl
          pkgs.jaq
        ];
        environment = {
          FORGEJO_WORK_DIR = cfg.stateDir;
          FORGEJO_CUSTOM = cfg.customDir;
        };
        serviceConfig = {
          Type = "oneshot";
          User = cfg.user;
          Group = cfg.group;
          RuntimeDirectory = "${name}-config";
          UMask = "0077";
          LoadCredential = [
            "github-mirror-token:${config.sops.secrets."${name}-github-mirror-token".path}"
          ];
        };
        enableStrictShellChecks = true;
        script = lib.mkMerge [
          (lib.mkBefore ''
            base=http://127.0.0.1:${toString port}/api/v1
            for _ in $(seq 60); do
              curl -fsS "http://127.0.0.1:${toString port}/api/healthz" > /dev/null 2>&1 && break
              sleep 2
            done
            curl -fsS "http://127.0.0.1:${toString port}/api/healthz" > /dev/null
            token_name=config-$(date +%s%N)
            token=$(forgejo admin user generate-access-token --username ${operator} --token-name "$token_name" --scopes write:admin,write:repository --raw)
            printf 'Authorization: token %s\n' "$token" > "$RUNTIME_DIRECTORY/auth"
            unset token
            api() {
              curl -fsS -H @"$RUNTIME_DIRECTORY/auth" -H 'Content-Type: application/json' "$@"
            }
            trap 'api -X DELETE "$base/admin/users/${operator}/tokens/$token_name" > /dev/null || echo "forgejo-config: revoking $token_name failed" >&2' EXIT
            api "$base/admin/users/${operator}/tokens" |
              jaq -r --arg current "$token_name" -f ${pkgs.writeText "stale-config-tokens.jq" ''.[] | select((.name | startswith("config-")) and .name != $current) | .id''} |
              while read -r id; do
                api -X DELETE "$base/admin/users/${operator}/tokens/$id" > /dev/null
              done
            protect() {
              if api "$base/repos/${repository}/branch_protections/$1" > /dev/null 2>&1; then
                api -X PATCH "$base/repos/${repository}/branch_protections/$1" --data "$2" > /dev/null
              else
                api -X POST "$base/repos/${repository}/branch_protections" --data "$2" > /dev/null
              fi
            }
          '')
          (lib.concatStrings (
            lib.mapAttrsToList (
              branch: protection: "protect ${branch} ${lib.escapeShellArg (builtins.toJSON protection)}\n"
            ) protections
          ))
          ''
            api -X PATCH "$base/repos/${repository}" --data '{"private":false}' > /dev/null
          ''
          ''
            api "$base/repos/${repository}/branch_protections" |
              jaq -r --argjson keep '${builtins.toJSON (lib.attrNames protections)}' -f ${pkgs.writeText "undeclared-rules.jq" ".[] | .rule_name | select(. as $name | $keep | index($name) | not)"} |
              while read -r rule; do
                api -X DELETE "$base/repos/${repository}/branch_protections/$rule" > /dev/null
              done
          ''
          (lib.mkOrder 2000 ''
            settings=${pkgs.writeText "github-mirror.json" (builtins.toJSON mirror)}
            mirror=$(jaq -c --rawfile token "$CREDENTIALS_DIRECTORY/github-mirror-token" -f ${pkgs.writeText "github-mirror.jq" ''. + {remote_password: ($token | rtrimstr("\n"))}''} "$settings")
            stamp=${root}/github-mirror.sha256
            want=$(printf %s "$mirror" | sha256sum | cut -d' ' -f1)
            mirrors=$(api "$base/repos/${repository}/push_mirrors")
            have=$(printf %s "$mirrors" |
              jaq -r --arg url ${lib.escapeShellArg mirror.remote_address} -f ${pkgs.writeText "github-mirrors.jq" ".[] | select(.remote_address == $url) | .remote_name"})
            drift=$(printf %s "$mirrors" |
              jaq -r --slurpfile want "$settings" -f ${pkgs.writeText "github-mirror-drift.jq" "$want[0] as $w | [.[] | select(.remote_address == $w.remote_address)] | length != 1 or any(.[]; .branch_filter != $w.branch_filter or .sync_on_commit != $w.sync_on_commit)"})
            if [ "$drift" = true ] || [ "$(cat "$stamp" 2> /dev/null)" != "$want" ]; then
              printf %s "$mirror" | api -X POST "$base/repos/${repository}/push_mirrors" --data @- > /dev/null
              for remote in $have; do
                api -X DELETE "$base/repos/${repository}/push_mirrors/$remote" > /dev/null
              done
              api -X POST "$base/repos/${repository}/push_mirrors-sync" > /dev/null
              echo "$want" > "$stamp"
            fi
            unset mirror
          '')
        ];
      };
      systemd.timers."${name}-config" = {
        wantedBy = [ "timers.target" ];
        restartTriggers = [ config.systemd.units."${name}-config.service".text ];
        timerConfig = {
          OnActiveSec = "1min";
          OnUnitActiveSec = "1h";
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
        # shortcut: the client secret is in forgejo's argv while the CLI runs, pass it from a file once Forgejo's CLI or API takes one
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
