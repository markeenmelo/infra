{ config, inputs, ... }:
let
  inherit (config.fleet) domain;
  name = "bastion";
  repository = "marcos/infra";
in
{
  flake.modules.nixos.forgejo-runner =
    {
      config,
      lib,
      pkgs,
      ...
    }:
    let
      secret = config.sops.secrets."forgejo-runner-${name}".path;
      settings = (pkgs.formats.yaml { }).generate "forgejo-runner.yaml" {
        log.level = "info";
        runner = {
          file = "/var/lib/forgejo-runner/.runner";
          capacity = 2;
          timeout = "6h";
          labels = [ "${name}:host" ];
        };
        cache.enabled = false;
        host.workdir_parent = "/var/cache/forgejo-runner";
        server.connections.forgejo = {
          url = "https://git.${domain}/";
          uuid = "@uuid@";
          token_url = "file:$CREDENTIALS_DIRECTORY/token";
        };
      };
    in
    {
      sops.secrets."forgejo-runner-${name}" = {
        key = "forgejo/runner-${name}";
        restartUnits = [
          "forgejo.service"
          "forgejo-runner.service"
        ];
      };
      nix.settings.allowed-users = [ "forgejo-runner" ];
      systemd.services.forgejo = {
        serviceConfig.LoadCredential = [ "runner-${name}:${secret}" ];
        preStart = lib.mkAfter ''
          ${lib.getExe config.services.forgejo.package} forgejo-cli actions register --secret-file "$CREDENTIALS_DIRECTORY/runner-${name}" --name ${name} --scope ${repository} >/dev/null ||
            echo "forgejo: registering the ${name} runner failed" >&2
        '';
      };
      systemd.services.forgejo-runner = {
        description = "Forgejo Actions runner for bastion's host jobs";
        wantedBy = [
          "multi-user.target"
          "forgejo.service"
        ];
        wants = [ "network-online.target" ];
        after = [
          "network-online.target"
          "forgejo.service"
        ];
        partOf = [ "forgejo.service" ];
        bindsTo = [ "forgejo.service" ];
        path = [
          config.nix.package
          inputs.llm-agents.packages.${pkgs.stdenv.hostPlatform.system}.claude-code
          (pkgs.callPackage ../pkgs/pr-agent.nix { })
          pkgs.bash
          pkgs.coreutils
          pkgs.curl
          pkgs.diffutils
          pkgs.findutils
          pkgs.gawk
          pkgs.git
          pkgs.gnugrep
          pkgs.gnused
          pkgs.jaq
        ];
        environment.HOME = "/var/lib/forgejo-runner";
        enableStrictShellChecks = true;
        serviceConfig = {
          DynamicUser = true;
          User = "forgejo-runner";
          StateDirectory = "forgejo-runner";
          CacheDirectory = "forgejo-runner";
          RuntimeDirectory = "forgejo-runner";
          WorkingDirectory = "%S/forgejo-runner";
          ExecPaths = [ "/var/cache/forgejo-runner" ];
          LoadCredential = "token:${secret}";
          ExecStartPre = pkgs.writeShellScript "forgejo-runner-config" ''
            secret=$(${lib.getExe' pkgs.coreutils "cat"} "$CREDENTIALS_DIRECTORY/token")
            hex=$(printf %s "''${secret:0:16}" | ${lib.getExe' pkgs.coreutils "od"} -An -tx1 | ${lib.getExe' pkgs.coreutils "tr"} -d ' \n')
            ${lib.getExe pkgs.gnused} "s/@uuid@/''${hex:0:8}-''${hex:8:4}-''${hex:12:4}-''${hex:16:4}-''${hex:20:12}/" ${settings} > "$RUNTIME_DIRECTORY/config.yaml"
          '';
          ExecStart = "${lib.getExe pkgs.forgejo-runner} daemon --config %t/forgejo-runner/config.yaml";
          Restart = "on-failure";
          RestartSec = 30;
          Nice = 10;
          IOSchedulingClass = "idle";
          PrivateTmp = true;
          ProtectSystem = "strict";
          ProtectHome = true;
          NoNewPrivileges = true;
        };
      };
    };
}
