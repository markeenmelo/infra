{ config, inputs, ... }:
let
  inherit (config.flake.modules) homeManager;
  inherit (config.flake.modules.nixos) steam;
  gameMode =
    { lib, ... }:
    {
      imports = [ "${inputs.jovian}/modules" ];
      jovian.steam.enable = true;
      services.orca.enable = false;
      security.wrappers.galileo-mura-extractor.enable = false;
      security.polkit.extraConfig = lib.mkBefore ''
        polkit.addRule(function (action, subject) {
          if (action.id.indexOf("org.valve.policykit.") == 0) {
            return polkit.Result.NO;
          }
        });
      '';
      services.upower.criticalPowerAction = lib.mkForce "PowerOff";
      systemd.user.services.gamescope-session = {
        overrideStrategy = "asDropin";
        wants = [ "steam-config-patcher.service" ];
        after = [ "steam-config-patcher.service" ];
      };
      nixpkgs.config.allowUnfreePackages = [
        "steam-jupiter-unwrapped"
        "steamdeck-hw-theme"
      ];
    };
in
{
  flake.modules.nixos.game-mode = gameMode;

  flake.modules.nixos.steam =
    { pkgs, ... }:
    {
      programs.steam = {
        enable = true;
        extraCompatPackages = [ pkgs.proton-ge-bin ];
        protontricks.enable = true;
      };
      nixpkgs.config.allowUnfreePackages = [
        "steam"
        "steam-unwrapped"
      ];
    };

  flake.modules.nixos.gaming =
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
      imports = [ steam ];
      specialisation.game-mode.configuration =
        args:
        lib.recursiveUpdate (gameMode args) {
          home-manager.users.marcos.imports = [ homeManager.steam-config ];
        };
      programs.gamemode = {
        enable = true;
        settings.custom = {
          start = "${systemd}/bin/systemd-run --user --collect --unit=gamemode-performance ${profiles} launch --profile performance --reason GameMode ${pkgs.coreutils}/bin/sleep infinity";
          end = "${systemd}/bin/systemctl --user stop gamemode-performance";
        };
      };
      home-manager.users.marcos.imports = [ homeManager.gaming ];
      users.users.marcos.extraGroups = [ "gamemode" ];
    };

  flake.modules.homeManager.steam-config =
    { lib, ... }:
    {
      imports = [ inputs.steam-config-nix.homeModules.default ];
      programs.steam.config = {
        enable = true;
        onSteamRunning = "skip";
      };
      systemd.user.services.steam-config-patcher.Service = {
        Type = lib.mkForce "oneshot";
        TimeoutStartSec = "1min";
      };
    };

  flake.modules.homeManager.gaming = {
    programs.mangohud = {
      enable = true;
      settings = {
        no_display = true;
        toggle_hud = "Shift_R+F12";
        horizontal = true;
        fps = true;
        frametime = true;
        cpu_stats = true;
        cpu_temp = true;
        gpu_stats = true;
        gpu_temp = true;
      };
    };
    programs.umbriel.settings.window_rule = [
      {
        match.app_id = "^steam_app_.*$";
        tearing = true;
        vrr = "always";
        confine_pointer = true;
      }
    ];
  };
}
