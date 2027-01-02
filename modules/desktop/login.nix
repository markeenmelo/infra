{ inputs, ... }:
let
  greeterFor =
    pkgs:
    let
      pollen = inputs.pollen.packages.${pkgs.stdenv.hostPlatform.system};
    in
    pollen.pollen-greeter.overrideAttrs (old: {
      mesonFlags = old.mesonFlags ++ [
        "-Dgreeter_init=custom"
        "-Dgreeter_umbriel=${pkgs.lib.getExe pollen.umbriel}"
      ];
    });
in
{
  perSystem =
    { pkgs, ... }:
    let
      pollen = inputs.pollen.packages.${pkgs.stdenv.hostPlatform.system};
    in
    {
      checks.pollen =
        pkgs.runCommand "pollen"
          {
            packages = [
              (greeterFor pkgs)
              pollen.luciole
              pollen.pollen-calc
              pollen.pollen-session
              pollen.pollen-settings
              pollen.xdg-desktop-portal-umbriel
            ];
          }
          ''
            test -x ${greeterFor pkgs}/bin/pollen-login
            test -x ${pollen.umbriel}/bin/start-umbriel-desktop
            test -e ${pollen.umbriel}/share/wayland-sessions/umbriel.desktop
            touch "$out"
          '';
    };

  flake.modules.nixos.desktop =
    {
      config,
      lib,
      pkgs,
      ...
    }:
    let
      greeter = greeterFor pkgs;
      pam = "${config.security.pam.package}/lib/security";
      home = "/var/lib/pollen-greeter";
    in
    {
      environment = {
        systemPackages = [ greeter ];
        pathsToLink = [ "/share/wayland-sessions" ];
        extraSetup = "rm -f \"$out/share/wayland-sessions/umbriel.desktop\"";
        etc."pollen-greeter/config.toml" = {
          mode = "0644";
          source = (pkgs.formats.toml { }).generate "pollen-greeter.toml" {
            session.default = "pollen";
            appearance.font_family = "NotoSans NFP Light";
          };
        };
      };
      services.dbus.packages = [ greeter ];
      users = {
        groups.greeter = { };
        users.greeter = {
          isSystemUser = true;
          group = "greeter";
          inherit home;
        };
      };
      security.pam.services = {
        pollen-login = {
          startSession = true;
          oo7.enable = true;
        };
        pollen-login-greeter.text = ''
          auth required ${pam}/pam_permit.so
          account required ${pam}/pam_permit.so
          password required ${pam}/pam_deny.so
          session required ${pam}/pam_env.so conffile=/etc/pam/environment readenv=0
          session required ${pam}/pam_unix.so
          session required ${config.systemd.package}/lib/security/pam_systemd.so
        '';
      };
      systemd = {
        defaultUnit = "graphical.target";
        services = {
          "autovt@tty1".enable = false;
          # shortcut: the login screen never turns the displays off, which the Odyssey's OLED needs; set a timeout once Pollen's login manager has one
          pollen-login = {
            description = "Pollen login screen";
            aliases = [ "display-manager.service" ];
            wantedBy = [ "graphical.target" ];
            wants = [ "systemd-user-sessions.service" ];
            after = [
              "systemd-user-sessions.service"
              "plymouth-quit-wait.service"
              "getty@tty1.service"
            ];
            conflicts = [ "getty@tty1.service" ];
            startLimitIntervalSec = 30;
            startLimitBurst = 5;
            restartIfChanged = false;
            serviceConfig = {
              ExecStart = lib.getExe' greeter "pollen-login";
              KillMode = "mixed";
              TimeoutStopSec = "15s";
              Restart = "always";
              RestartSec = 1;
            };
          };
        };
      };
      preservation.preserveAt."/persist".directories = [
        {
          directory = home;
          user = "greeter";
          group = "greeter";
          mode = "0700";
        }
        "/var/lib/pollen-login-appearance"
      ];
    };
}
