{
  flake.modules.nixos.desktop =
    { pkgs, ... }:
    {
      fonts = {
        enableDefaultPackages = false;
        packages = [
          pkgs.nerd-fonts.jetbrains-mono
          pkgs.nerd-fonts.noto
          pkgs.noto-fonts
          pkgs.noto-fonts-cjk-sans
          pkgs.noto-fonts-color-emoji
        ];
        fontconfig.defaultFonts = {
          monospace = [ "JetBrainsMono Nerd Font Mono" ];
          sansSerif = [ "NotoSans Nerd Font Propo" ];
          serif = [ "Noto Serif" ];
          emoji = [ "Noto Color Emoji" ];
        };
      };
      environment.sessionVariables.FREETYPE_PROPERTIES = "autofitter:no-stem-darkening=0";
    };

  flake.modules.homeManager.desktop =
    {
      lib,
      osConfig,
      pkgs,
      ...
    }:
    let
      inherit (osConfig.fonts.fontconfig) defaultFonts;
    in
    {
      home.pointerCursor = {
        enable = true;
        package = pkgs.bibata-cursors;
        name = "Bibata-Modern-Classic";
        size = 24;
        gtk.enable = true;
      };
      gtk.font = {
        package = pkgs.nerd-fonts.noto;
        name = lib.head defaultFonts.sansSerif;
      };
    };
}
