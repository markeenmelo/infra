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
  checks = [
    "check / check (pull_request)"
    "review / claude-code (pull_request_target)"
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
  operatorMerges =
    branch: contexts:
    rule branch {
      enable_merge_whitelist = true;
      merge_whitelist_usernames = [ operator ];
      enable_status_check = contexts != [ ];
      status_check_contexts = contexts;
    };
  protections = {
    ${repository} = operatorMerges "main" checks;
    "${operator}/workflows" = operatorMerges "main" [ ];
    "${operator}/xuxulo" = operatorMerges "master" [ "check / check (pull_request)" ];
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
      protect =
        project: protection:
        "protect ${project} ${protection.rule_name} ${lib.escapeShellArg (builtins.toJSON protection)}\n";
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
            DISABLE_REGISTRATION = true;
            ENABLE_INTERNAL_SIGNIN = false;
          };
          "service.explore".REQUIRE_SIGNIN_VIEW = true;
          repository.DEFAULT_PRIVATE = "private";
          openid = {
            ENABLE_OPENID_SIGNIN = false;
            ENABLE_OPENID_SIGNUP = false;
          };
          session.COOKIE_SECURE = true;
          mailer.ENABLED = false;
          "cron.update_checker".ENABLED = false;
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
            token=$(forgejo admin user generate-access-token --username ${operator} --token-name "$token_name" --scopes write:admin,write:repository,write:user --raw)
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
              if api "$base/repos/$1/branch_protections/$2" > /dev/null 2>&1; then
                api -X PATCH "$base/repos/$1/branch_protections/$2" --data "$3" > /dev/null
              else
                api -X POST "$base/repos/$1/branch_protections" --data "$3" > /dev/null
              fi
              api "$base/repos/$1/branch_protections" |
                jaq -r --arg keep "$2" -f ${pkgs.writeText "undeclared-rules.jq" ".[] | .rule_name | select(. != $keep)"} |
                while read -r rule; do
                  api -X DELETE "$base/repos/$1/branch_protections/$rule" > /dev/null
                done
            }
          '')
          (protect repository protections.${repository})
          ''
            api -X PATCH "$base/repos/${repository}" --data '{"private":true}' > /dev/null
          ''
          (lib.mkOrder 2200 (
            lib.concatStrings (lib.mapAttrsToList protect (removeAttrs protections [ repository ]))
          ))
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
        # shortcut: the client secret is in forgejo's argv while the CLI runs, on the starts where the source, its secret or the Forgejo package changed; pass it from a file once Forgejo's CLI or API takes one
        preStart = lib.mkAfter ''
          stamp=${cfg.stateDir}/authelia-oauth.sha256
          want=$(printf '%s\n' ${cfg.package} ${lib.escapeShellArg oauth} | cat - "$CREDENTIALS_DIRECTORY/oidc-client-secret" | sha256sum)
          id=$(${lib.getExe cfg.package} admin auth list | while read -r source label _; do [ "$label" != authelia ] || echo "$source"; done)
          if [ ! -s "$CREDENTIALS_DIRECTORY/oidc-client-secret" ]; then
            echo "forgejo: the authelia client secret is missing or empty, keeping the source as it was" >&2
          elif [ -n "$id" ] && [ "$(cat "$stamp" 2> /dev/null)" = "$want" ]; then
            :
          elif [ -n "$id" ]; then
            if ${lib.getExe cfg.package} admin auth update-oauth --id "$id" ${oauth} --secret "$(cat "$CREDENTIALS_DIRECTORY/oidc-client-secret")"; then
              printf '%s\n' "$want" > "$stamp" || echo "forgejo: recording the authelia stamp failed" >&2
            else
              echo "forgejo: updating the authelia source failed, keeping it as it was" >&2
            fi
          elif ${lib.getExe cfg.package} admin auth add-oauth ${oauth} --secret "$(cat "$CREDENTIALS_DIRECTORY/oidc-client-secret")"; then
            printf '%s\n' "$want" > "$stamp" || echo "forgejo: recording the authelia stamp failed" >&2
          else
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
        web.apps.git = {
          inherit port;
          localClients = [ config.services.forgejo.user ];
        };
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
