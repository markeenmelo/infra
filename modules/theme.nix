{
  flake.modules.nixos.desktop =
    { pkgs, ... }:
    {
      fonts = {
        packages = [
          pkgs.nerd-fonts.jetbrains-mono
          pkgs.nerd-fonts.noto
          pkgs.noto-fonts
          pkgs.noto-fonts-color-emoji
        ];
        fontconfig.defaultFonts = {
          monospace = [ "JetBrainsMono Nerd Font Mono" ];
          sansSerif = [ "NotoSans Nerd Font Propo" ];
          serif = [ "Noto Serif" ];
          emoji = [ "Noto Color Emoji" ];
        };
      };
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
        size = 11;
      };
      dconf.settings."org/gnome/desktop/interface" = {
        monospace-font-name = "${lib.head defaultFonts.monospace} 11";
        document-font-name = "${lib.head defaultFonts.serif} 11";
      };
    };
}
