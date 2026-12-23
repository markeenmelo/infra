{ config, ... }:
let
  inherit (config.flake.modules) homeManager;
  inherit (config.flake.modules.nixos) gamemode steam;
in
{
  flake.modules.nixos.steam =
    { pkgs, ... }:
    {
      programs.steam = {
        enable = true;
        extraCompatPackages = [ pkgs.proton-ge-bin ];
      };
      nixpkgs.config.allowUnfreePackages = [
        "steam"
        "steam-unwrapped"
      ];
    };

  flake.modules.nixos.gamemode =
    {
      config,
      lib,
      pkgs,
      ...
    }:
    let
      profiles = lib.getExe' config.services.power-profiles-daemon.package "powerprofilesctl";
      systemd = config.systemd.package;
    in
    {
      services.power-profiles-daemon.enable = true;
      programs.gamemode = {
        enable = true;
        settings.custom = {
          start = "${systemd}/bin/systemd-run --user --collect --unit=gamemode-performance ${profiles} launch --profile performance --reason GameMode ${pkgs.coreutils}/bin/sleep infinity";
          end = "${systemd}/bin/systemctl --user stop gamemode-performance";
        };
      };
    };

  flake.modules.nixos.gaming = {
    imports = [
      steam
      gamemode
    ];
    home-manager.users.marcos.imports = [ homeManager.gaming ];
    users.users.marcos.extraGroups = [ "gamemode" ];
  };

  flake.modules.homeManager.gaming =
    { lib, pkgs, ... }:
    let
      color = role: "{{colors.${role}.default.hex_stripped}}";
    in
    {
      programs.mangohud.enable = true;
      programs.noctalia.settings.theme.templates.user.mangohud = {
        input_path = pkgs.writeText "MangoHud.conf" (
          lib.generators.toKeyValue
            {
              mkKeyValue = key: value: if value == true then key else "${key}=${toString value}";
            }
            {
              no_display = true;
              toggle_hud = "Shift_R+F12";
              horizontal = true;
              fps = true;
              frametime = true;
              cpu_stats = true;
              cpu_temp = true;
              gpu_stats = true;
              gpu_temp = true;
              background_alpha = "0.92";
              text_color = color "on_surface";
              text_outline_color = color "surface";
              background_color = color "surface";
              gpu_color = color "primary";
              cpu_color = color "primary_fixed_dim";
              vram_color = color "tertiary_fixed_dim";
              frametime_color = color "primary";
              engine_color = color "secondary_fixed_dim";
              wine_color = color "secondary_fixed_dim";
              io_color = color "secondary";
              battery_color = color "on_surface_variant";
              media_player_color = color "on_surface";
            }
        );
        output_path = "$XDG_CONFIG_HOME/MangoHud/MangoHud.conf";
      };
      programs.umbriel.settings.workspace = [
        {
          name = "games";
          persistent = false;
        }
      ];
      programs.umbriel.settings.window_rule = [
        {
          match.app_id = "^steam_app_.*$";
          default_workspace = "games";
          tearing = true;
          vrr = "always";
          confine_pointer = true;
        }
      ];
    };
}
