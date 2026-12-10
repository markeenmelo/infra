{ config, ... }:
let
  inherit (config.fleet) domain;
  port = 3001;
  root = "/srv/jobops";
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
      # Claude Code 2.1.211
      image = pkgs.dockerTools.pullImage {
        imageName = "ghcr.io/dakheera47/job-ops";
        imageDigest = "sha256:48b629cd26eb8a6040792f548293e664c5a075908bed858b1c9ba6c89308fa19";
        hash = "sha256-xw1RJJNF5njM8SmVXn52g1iIFPh2ZeEaqnJot0C0gQE=";
        finalImageTag = "v0.14.0";
        arch = "amd64";
      };
      inherit (config.vpnNamespaces.${vpn}) namespaceAddress bridgeAddress;
      claudePolicy = pkgs.writeText "managed-settings.json" (
        builtins.toJSON {
          env = {
            DISABLE_UPDATES = "1";
            DISABLE_AUTOUPDATER = "1";
          };
          allowedMcpServers = [ ];
          permissions.deny = [
            "Agent"
            "Bash"
            "BashOutput"
            "CronCreate"
            "CronDelete"
            "CronList"
            "DesignSync"
            "Edit"
            "EnterWorktree"
            "ExitWorktree"
            "Glob"
            "Grep"
            "KillShell"
            "LSP"
            "ListAgents"
            "ListMcpResourcesTool"
            "LS"
            "Monitor"
            "MultiEdit"
            "NotebookEdit"
            "NotebookRead"
            "PushNotification"
            "Read"
            "ReadMcpResourceTool"
            "RemoteTrigger"
            "ScheduleWakeup"
            "SendMessage"
            "Skill"
            "SlashCommand"
            "Task"
            "TaskOutput"
            "TaskStop"
            "ToolSearch"
            "WebFetch"
            "WebSearch"
            "Workflow"
            "Write"
          ];
        }
      );
    in
    {
      assertions = [
        {
          assertion = config.networking.nftables.tables ? arr;
          message = "jobops runs in the arr apps' PIA namespace and relies on the arr nftables table to confine it: import arr on the same host.";
        }
      ];
      virtualisation.oci-containers.containers.jobops = {
        imageFile = image;
        image = "${image.imageName}:${image.imageTag}";
        environment = {
          TZ = config.time.timeZone;
          JOBOPS_PUBLIC_BASE_URL = "https://${hostname}";
          JOBOPS_DISABLE_ANALYTICS = "true";
          SSO_OIDC_ISSUER_URL = "https://auth.${domain}";
          SSO_OIDC_CLIENT_ID = "jobops";
          SSO_OIDC_DISPLAY_NAME = "Authelia";
          LLM_PROVIDER = "claude_cli";
          DISABLE_UPDATES = "1";
          DISABLE_AUTOUPDATER = "1";
        };
        environmentFiles = [ config.sops.templates."jobops.env".path ];
        volumes = [
          "${root}:/app/data"
          "${claudePolicy}:/etc/claude-code/managed-settings.json:ro"
        ];
        extraOptions = [
          "--network=ns:/run/netns/${vpn}"
          "--security-opt=no-new-privileges"
          "--add-host=auth.${domain}:${bridgeAddress}"
          "--init"
        ];
      };
      systemd.services.podman-jobops = {
        vpnConfinement = {
          enable = true;
          vpnNamespace = vpn;
        };
        unitConfig.RequiresMountsFor = root;
        serviceConfig = {
          SuccessExitStatus = [ 143 ];
          ExecStartPre = [
            "+${lib.getExe' config.systemd.package "systemd-tmpfiles"} --create --prefix=${root}"
          ];
        };
      };
      systemd.tmpfiles.settings.jobops.${root}.d = {
        user = "root";
        group = "root";
        mode = "0700";
      };
      sops = {
        secrets.jobops-claude-token = {
          key = "agents/claude-token";
          sopsFile = ../secrets/shared/agents.yaml;
        };
        templates."jobops.env" = {
          content = "CLAUDE_CODE_OAUTH_TOKEN=${config.sops.placeholder.jobops-claude-token}";
          restartUnits = [ "podman-jobops.service" ];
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
