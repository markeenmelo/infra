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
      wake = pkgs.writeShellScript "wake" ''
        touch "$XDG_RUNTIME_DIR/woke"
        ${screen} --on --mode 1920x1280 --scale 1.5
        sleep 2
        rm -f "$XDG_RUNTIME_DIR/woke"
      '';
      powerButton = pkgs.writeShellScript "power-button" ''
        sleep 1
        [ -e "$XDG_RUNTIME_DIR/woke" ] || ${lib.getExe' pkgs.procps "pkill"} -USR1 -x -u ${user} swayidle
      '';
      restart = pkgs.writeShellScriptBin "xdg-open" ''
        [ "$1" != reboot:now ] || exec ${lib.getExe' pkgs.systemd "systemctl"} reboot
      '';
      browser = pkgs.writeShellScript "dashboard" ''
        export PATH=${restart}/bin:$PATH
        ${screen} --scale 1.5
        ${lib.getExe pkgs.swayidle} timeout 300 "${screen} --off" resume ${wake} lock ${powerButton} &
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
          URLAllowlist = [
            "https://${home}"
            "reboot:*"
          ];
          AutoLaunchProtocolsFromOrigins = [
            {
              protocol = "reboot";
              allowed_origins = [ "https://${home}" ];
            }
          ];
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
      security.polkit.extraConfig = ''
        polkit.addRule(function(action, subject) {
          var reboot = ["org.freedesktop.login1.reboot", "org.freedesktop.login1.reboot-multiple-sessions"];
          if (reboot.indexOf(action.id) >= 0 && subject.user === "${user}")
            return polkit.Result.YES;
        });
      '';
      systemd.services."autovt@tty1".enable = false;
      systemd.services.cage-tty1 = {
        wants = [ "tailscaled.service" ];
        after = [ "tailscaled.service" ];
        serviceConfig = {
          ExecStartPre = "-+${lib.getExe pkgs.brightnessctl} --device=intel_backlight set 25%";
          Restart = "always";
          RestartSec = 5;
        };
      };
    };
}
