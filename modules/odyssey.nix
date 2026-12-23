{
  flake.modules.nixos.desktop = {
    hardware.i2c.enable = true;
    users.users.marcos.extraGroups = [ "i2c" ];
  };

  flake.modules.homeManager.desktop =
    { lib, pkgs, ... }:
    let
      odyssey = "Samsung Electric Company Odyssey G93SC HCSY300098";
    in
    {
      home.packages = [ pkgs.ddcutil ];
      programs.noctalia.settings.brightness.enable_ddcutil = true;
      programs.umbriel.settings = {
        output.${odyssey} = {
          mode = lib.mkDefault "5120x1440@120";
          sdr_white = 160;
          layout.scrolling.default_extent_fraction = 1.0 / 3;
        };
        workspace =
          map
            (name: {
              inherit name;
              home_output = odyssey;
            })
            [
              "web"
              "code"
              "chat"
            ];
      };
    };
}
