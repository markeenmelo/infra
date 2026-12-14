{ config, ... }:
let
  inherit (config.fleet) domain;
  port = 2586;
in
{
  flake.modules.nixos.ntfy =
    { config, ... }:
    let
      secret = name: { key = "ntfy/${name}"; };
    in
    {
      sops = {
        secrets = {
          ntfy-publisher-hash = secret "publisher-hash";
          ntfy-publisher-token = secret "publisher-token";
        };
        templates."ntfy.env" = {
          content = ''
            NTFY_AUTH_USERS='publisher:${config.sops.placeholder.ntfy-publisher-hash}:user'
            NTFY_AUTH_TOKENS='publisher:${config.sops.placeholder.ntfy-publisher-token}'
          '';
          restartUnits = [ "ntfy-sh.service" ];
        };
      };
      services.ntfy-sh = {
        enable = true;
        settings = {
          base-url = "https://ntfy.${domain}";
          listen-http = "127.0.0.1:${toString port}";
          behind-proxy = true;
          auth-default-access = "deny-all";
          auth-access = [
            "*:alerts:ro"
            "publisher:*:wo"
          ];
        };
        environmentFile = config.sops.templates."ntfy.env".path;
      };
      preservation.preserveAt."/persist".directories = [
        {
          directory = "/var/lib/private/ntfy-sh";
          configureParent = true;
          parent.mode = "0700";
        }
      ];
      fleet.web.apps.ntfy.port = port;
      fleet.loopbackGuards.ntfy = {
        ports = [ port ];
        users = [
          "root"
          config.services.caddy.user
          "grafana"
        ];
      };
    };

  flake.modules.homeManager.desktop =
    { lib, pkgs, ... }:
    let
      notify = pkgs.writeShellScript "ntfy-notify" ''
        urgency=normal
        if [ "''${NTFY_PRIORITY:-3}" -ge 4 ]; then urgency=critical; fi
        exec ${lib.getExe' pkgs.libnotify "notify-send"} --app-name=ntfy --urgency="$urgency" -- "''${NTFY_TITLE:-alerts}" "$NTFY_MESSAGE"
      '';
    in
    {
      systemd.user.services.ntfy-alerts = {
        Unit = {
          Description = "Show the fleet's alerts as desktop notifications";
          After = [ "graphical-session.target" ];
          PartOf = [ "graphical-session.target" ];
        };
        Service = {
          ExecStart = "${lib.getExe' pkgs.ntfy-sh "ntfy"} subscribe ntfy.${domain}/alerts ${notify}";
          Environment = "PATH=${lib.makeBinPath [ pkgs.bash ]}";
          Restart = "always";
          RestartSec = 30;
        };
        Install.WantedBy = [ "graphical-session.target" ];
      };
    };
}
