{
  flake.modules.nixos.desktop = {
    hardware.i2c.enable = true;
    users.users.marcos.extraGroups = [ "i2c" ];
  };

  flake.modules.homeManager.desktop =
    {
      lib,
      osConfig,
      pkgs,
      ...
    }:
    let
      otherInput = {
        thinkpad = "0x0f"; # DisplayPort-1, beast
        beast = "0x12"; # HDMI-2, thinkpad
      };
    in
    {
      home.packages = [ pkgs.ddcutil ];
      programs.noctalia.settings.brightness.enable_ddcutil = true;
      programs.umbriel.settings = {
        output."Samsung Electric Company Odyssey G93SC HCSY300098" = {
          mode = lib.mkDefault "5120x1440@120";
          sdr_white = 160;
          layout.scrolling.default_extent_fraction = 1.0 / 3;
        };
        keybinds."Mod+I" = {
          action = "spawn ${lib.getExe pkgs.ddcutil} --model 'Odyssey G93SC' --noverify setvcp 60 ${
            otherInput.${osConfig.networking.hostName}
          }";
          repeat = false;
        };
      };
    };
}
