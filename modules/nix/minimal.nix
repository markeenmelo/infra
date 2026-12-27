{
  flake.modules.nixos.minimal =
    { lib, ... }:
    {
      environment.defaultPackages = [ ];
      system.disableInstallerTools = true;
      programs.nano.enable = false;
      services.resolved.settings.Resolve = {
        LLMNR = false;
        MulticastDNS = false;
      };
      security.wrappers =
        lib.genAttrs
          [
            "mount"
            "newgidmap"
            "newgrp"
            "newuidmap"
            "sg"
            "su"
            "sudoedit"
            "umount"
          ]
          (_: {
            enable = false;
          });
      systemd = lib.genAttrs [ "services" "sockets" ] (
        _:
        lib.genAttrs [ "systemd-importd" "systemd-machined" ] (_: {
          enable = false;
        })
      );
    };
}
