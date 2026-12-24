{
  flake.modules.nixos.desktop = {
    hardware.i2c.enable = true;
    users.users.marcos.extraGroups = [ "i2c" ];
  };

  flake.modules.homeManager.desktop =
    {
      lib,
      pkgs,
      ...
    }:
    let
      odyssey = "Samsung Electric Company Odyssey G93SC HCSY300098";
      switchInput = pkgs.writeShellApplication {
        name = "odyssey-switch-input";
        runtimeInputs = [ pkgs.ddcutil ];
        text = ''
          monitor=(--model "Odyssey G93SC")
          # 0x0f is DisplayPort-1, beast; 0x12 is HDMI-2, the thinkpad
          case "$(ddcutil "''${monitor[@]}" --terse getvcp 60)" in
            *" x0f") input=0x12 ;;
            *" x12") input=0x0f ;;
            *) exit 1 ;;
          esac
          ddcutil "''${monitor[@]}" --noverify setvcp 60 "$input"
        '';
      };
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
        keybinds = {
          "Mod+I" = {
            action = "spawn ${lib.getExe switchInput}";
            repeat = false;
          };
          "Mod+Shift+I" = {
            action = "output-toggle '${odyssey}'";
            allow_when_locked = true;
            repeat = false;
          };
        };
      };
    };
}
