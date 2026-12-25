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
      screen = "${lib.getExe pkgs.wlr-randr} --output DSI-1";
      browser = pkgs.writeShellScript "dashboard" ''
        ${screen} --scale 1.5
        ${lib.getExe pkgs.swayidle} -w timeout 300 "${screen} --off" \
          resume "${screen} --on --mode 1920x1280 --scale 1.5" &
        exec ${lib.getExe pkgs.chromium} \
          --kiosk \
          --force-dark-mode \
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
          ExecStartPre = "-+${lib.getExe pkgs.brightnessctl} --device=intel_backlight set 40%";
          Restart = "always";
          RestartSec = 5;
        };
      };
    };
}
