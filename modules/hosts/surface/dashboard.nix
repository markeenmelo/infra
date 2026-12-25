{ config, ... }:
let
  inherit (config.fleet) domain hosts;
  home = "home.${domain}";
in
{
  fleet.hosts.surface.module =
    { lib, pkgs, ... }:
    let
      user = "kiosk";
      directory = "/home/${user}";
      browser = pkgs.writeShellScript "dashboard" ''
        ${lib.getExe pkgs.wlr-randr} --output DSI-1 --scale 1.5
        exec ${lib.getExe pkgs.chromium} \
          --kiosk \
          --no-first-run \
          --hide-crash-restore-bubble \
          --ozone-platform=wayland \
          "https://${home}/nixos-lovelace?kiosk"
      '';
    in
    {
      networking.hosts.${hosts.bastion.tailnetAddress} = [ home ];
      users.users.${user} = {
        isNormalUser = true;
        home = directory;
      };
      preservation.preserveAt."/persist".directories = [
        {
          inherit directory user;
          group = "users";
          mode = "0700";
        }
      ];
      programs.chromium = {
        enable = true;
        extraOpts = {
          URLBlocklist = [ "*" ];
          URLAllowlist = [ "https://${home}" ];
          PasswordManagerEnabled = false;
          TranslateEnabled = false;
          MetricsReportingEnabled = false;
        };
      };
      services.cage = {
        enable = true;
        inherit user;
        program = browser;
        restartIfChanged = true;
        extraArguments = [
          "-d"
          "-s"
        ];
      };
      systemd.services.cage-tty1 = {
        wants = [ "tailscaled.service" ];
        after = [ "tailscaled.service" ];
        serviceConfig = {
          Restart = "always";
          RestartSec = 5;
        };
      };
    };
}
