{
  config,
  inputs,
  lib,
  ...
}:
let
  ports = config.fleet.phoneLinkPorts;
  handset = pkgs: pkgs.callPackage ../../pkgs/handset.nix { src = inputs.handset; };
in
{
  options.fleet.phoneLinkPorts = lib.mkOption {
    type = lib.types.submodule {
      options = lib.genAttrs [ "from" "to" ] (
        end:
        lib.mkOption {
          type = lib.types.port;
          description = "The `${end}` end of the range.";
        }
      );
    };
    description = "TCP ports KDE Connect listens and sends files on, the first of them also its UDP discovery port: the workstations open them on the tailnet and the `tofu` app hands them to `opentofu/tailscale`, which lets only the operator's phone and the workstations use them.";
  };

  config = {
    fleet.phoneLinkPorts = {
      from = 1716;
      to = 1764;
    };

    flake.checks.${config.fleet.hosts.thinkpad.system}.handset =
      handset config.flake.nixosConfigurations.thinkpad.pkgs;

    flake.modules.nixos.desktop =
      { config, ... }:
      {
        networking.firewall.interfaces.${config.services.tailscale.interfaceName} = {
          allowedTCPPortRanges = [ ports ];
          allowedUDPPorts = [ ports.from ];
        };
      };

    flake.modules.homeManager.desktop =
      { pkgs, ... }:
      {
        services.kdeconnect.enable = true;
        home.packages = [ pkgs.glib ];
      };

    flake.modules.nixos.phone-calls = {
      home-manager.users.marcos =
        { lib, pkgs, ... }:
        {
          home.packages = [ (handset pkgs) ];
          systemd.user.services.handset = {
            Unit = {
              Description = "Answer the phone's calls over Bluetooth";
              After = [ "graphical-session.target" ];
              PartOf = [ "graphical-session.target" ];
              X-RestartIfChanged = false;
            };
            Service = {
              ExecStart = "${lib.getExe (handset pkgs)} --hidden";
              Restart = "on-failure";
              RestartSec = 30;
            };
            Install.WantedBy = [ "graphical-session.target" ];
          };
        };
    };
  };
}
