{ inputs, ... }:
{
  flake.modules.nixos.desktop =
    { lib, pkgs, ... }:
    {
      imports = [ inputs.stylix.nixosModules.stylix ];
      stylix = {
        # shortcut: Stylix master trails nixpkgs unstable after a branch-off and warns on every evaluation; drop once their versions match again
        enableReleaseChecks = false;
        enable = true;
        base16Scheme = "${inputs.stylix.inputs.tinted-schemes}/base16/everforest.yaml";
        polarity = "dark";
        image = ../assets/wallpaper.jpg;
        overlays.enable = false;
        fonts = {
          sizes = {
            terminal = 14;
            applications = 12;
            desktop = 12;
            popups = 12;
          };
          monospace = {
            package = pkgs.nerd-fonts.jetbrains-mono;
            name = "JetBrainsMono Nerd Font Mono";
          };
          sansSerif = {
            package = pkgs.nerd-fonts.noto;
            name = "NotoSans Nerd Font Propo";
          };
          serif = {
            package = pkgs.noto-fonts;
            name = "Noto Serif";
          };
        };
        autoEnable = false;
        targets = {
          font-packages.enable = true;
          fontconfig.enable = true;
          console.enable = true;
          limine.enable = true;
          plymouth = {
            enable = true;
            logoAnimated = false;
          };
        };
        cursor = {
          package = pkgs.bibata-cursors;
          name = "Bibata-Modern-Classic";
          size = 24;
        };
        icons = {
          enable = true;
          package = pkgs.papirus-icon-theme;
          dark = "Papirus-Dark";
          light = "Papirus";
        };
      };
      home-manager.sharedModules = [
        {
          stylix = {
            autoEnable = false;
            targets = lib.mkMerge [
              (lib.genAttrs
                [
                  "font-packages"
                  "fontconfig"
                  "gtk"
                  "gnome"
                  "noctalia"
                  "zed"
                  "vesktop"
                  "mangohud"
                  "zen-browser"
                ]
                (_: {
                  enable = true;
                })
              )
              (lib.genAttrs [ "gtk" "gnome" "zed" "vesktop" "mangohud" ] (_: {
                colors.enable = false;
              }))
              {
                gnome.polarity.enable = false;
                zen-browser = {
                  enableCss = false;
                  profileNames = [ "default" ];
                };
              }
            ];
          };
        }
      ];
    };
}
