{ config, ... }:
let
  inherit (config.fleet) domain;
  name = "renovate";
  projects = [ "marcos/xuxulo" ];
  mondays = [ "* * * * 1" ];
in
{
  flake.modules.nixos.${name} =
    {
      config,
      lib,
      pkgs,
      ...
    }:
    {
      sops.secrets."${name}-forgejo-token".key = "${name}/forgejo-token";
      services.${name} = {
        enable = true;
        schedule = "13:30 UTC";
        credentials.RENOVATE_TOKEN = config.sops.secrets."${name}-forgejo-token".path;
        runtimePackages = [ pkgs.nodejs_24 ];
        settings = {
          platform = "forgejo";
          endpoint = "https://git.${domain}/";
          gitAuthor = "Renovate <${name}@${domain}>";
          repositories = projects;
          binarySource = "global";
          onboarding = false;
          requireConfig = "optional";
          githubTokenWarn = false;
          enabledManagers = [ "npm" ];
          extends = [
            "config:recommended"
            "group:allNonMajor"
          ];
          timezone = "UTC";
          schedule = mondays;
          prHourlyLimit = 0;
          minimumReleaseAge = "7 days";
          minimumReleaseAgePackageManagerSync = true;
          lockFileMaintenance = {
            enabled = true;
            schedule = mondays;
          };
          osvVulnerabilityAlerts = true;
        };
      };
      systemd.services.${name} = {
        after = [
          "forgejo.service"
          "caddy.service"
        ];
        serviceConfig = {
          RuntimeMaxSec = "1h";
          InaccessiblePaths = [ "/run/tailscale" ];
          IPAddressAllow = "localhost";
          IPAddressDeny = import ../operating/_private-ranges.nix ++ [ "::/0" ];
        };
      };
      systemd.services.forgejo-config.script = lib.mkOrder 2100 ''
        api -X PATCH "$base/admin/users/${name}" \
          --data '{"login_name":"${name}","source_id":0,"restricted":true,"admin":false,"max_repo_creation":0}' > /dev/null
        ${lib.concatMapStrings (project: ''
          api -X PUT "$base/repos/${project}/collaborators/${name}" --data '{"permission":"write"}' > /dev/null
        '') projects}
      '';
    };
}
