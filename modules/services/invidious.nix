{ config, inputs, ... }:
let
  inherit (config.fleet) domain;
  inherit (config.flake.modules.nixos) postgresql;
  port = 3002;
  companionPort = 8282;
  keys = "/var/lib/invidious-companion";
  hostname = "youtube.${domain}";
in
{
  flake.modules.homeManager.desktop.programs.zen-browser.policies."3rdparty".Extensions."uBlock0@raymondhill.net".toOverwrite.filters =
    [
      "${hostname}##:matches-path(/feed/subscriptions) .pure-u-md-1-4:has(.bottom-right-overlay):not(:has(p.length))"
    ];

  flake.modules.nixos.invidious =
    {
      config,
      lib,
      pkgs,
      ...
    }:
    let
      user = "invidious";
    in
    {
      imports = [ postgresql ];
      users.users.${user} = {
        isSystemUser = true;
        group = user;
        uid = 363;
      };
      users.groups.${user}.gid = 363;
      services.invidious = {
        enable = true;
        inherit port;
        address = "127.0.0.1";
        domain = hostname;
        extraSettingsFile = "${keys}/settings.json";
        settings = {
          registration_enabled = false;
          log_level = "Warn";
          https_only = true;
          external_port = 443;
          invidious_companion = [
            { private_url = "http://127.0.0.1:${toString companionPort}/companion"; }
          ];
        };
      };
      systemd.services = {
        invidious-companion = {
          description = "Retrieve YouTube's video streams for Invidious";
          wants = [ "network-online.target" ];
          after = [ "network-online.target" ];
          wantedBy = [ "multi-user.target" ];
          environment = {
            HOST = "127.0.0.1";
            PORT = toString companionPort;
          };
          serviceConfig = lib.mkMerge [
            (import ./_sandboxed-service.nix)
            {
              DynamicUser = true;
              EnvironmentFile = "${keys}/env";
              ExecStart = lib.getExe (
                pkgs.callPackage ../../pkgs/invidious-companion.nix { src = inputs.invidious-companion; }
              );
              LogFilterPatterns = [
                "~^(<--|-->)"
                "~secret_key:"
              ];
              ProtectHome = true;
              Restart = "always";
              RestartSec = 5;
              SystemCallErrorNumber = "EPERM";
            }
          ];
        };
        invidious-companion-key = {
          description = "Generate the key Invidious and its companion share";
          unitConfig.RequiresMountsFor = keys;
          requiredBy = [
            "invidious.service"
            "invidious-companion.service"
          ];
          before = [
            "invidious.service"
            "invidious-companion.service"
          ];
          serviceConfig = {
            Type = "oneshot";
            RemainAfterExit = true;
            UMask = "0027";
          };
          enableStrictShellChecks = true;
          script = ''
            [ -s ${keys}/settings.json ] && [ -s ${keys}/env ] && exit 0
            key=$(head -c 512 /dev/urandom | LC_ALL=C tr -dc A-Za-z0-9 | cut -c 1-16)
            printf 'SERVER_SECRET_KEY=%s\n' "$key" > ${keys}/env.new
            printf '{"invidious_companion_key":"%s"}\n' "$key" > ${keys}/settings.json.new
            chgrp ${user} ${keys}/settings.json.new
            mv ${keys}/env.new ${keys}/env
            mv ${keys}/settings.json.new ${keys}/settings.json
          '';
        };
      };
      preservation.preserveAt."/persist".directories = [
        {
          directory = keys;
          user = "root";
          group = user;
          mode = "0750";
        }
        {
          directory = "/var/lib/private/invidious";
          configureParent = true;
          parent.mode = "0700";
        }
      ];
      fleet = {
        web.apps.youtube = { inherit port; };
        loopbackGuards.invidious-companion = {
          ports = [ companionPort ];
          users = [ user ];
        };
      };
    };
}
