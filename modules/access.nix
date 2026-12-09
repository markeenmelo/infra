{ config, ... }:
let
  inherit (config.flake.modules) homeManager;
  inherit (config.flake.modules.nixos) home-manager operator-login;
  home = {
    directory = "/home/marcos";
    user = "marcos";
    group = "users";
    mode = "0700";
  };
in
{
  flake.modules.nixos.base.users = {
    mutableUsers = false;
    users.root.hashedPassword = "!";
  };

  flake.modules.nixos.operator-login =
    {
      config,
      lib,
      pkgs,
      ...
    }:
    {
      imports = [ home-manager ];
      sops.secrets.marcos-password-hash = {
        sopsFile = lib.mkDefault ../secrets/shared/login.yaml;
        neededForUsers = true;
      };
      programs.zsh.enable = true;
      users.users.marcos = {
        isNormalUser = true;
        uid = 1000;
        description = "Marcos Melo";
        extraGroups = [ "wheel" ];
        shell = pkgs.zsh;
        hashedPasswordFile = config.sops.secrets.marcos-password-hash.path;
        openssh.authorizedKeys.keys = [ (import ./_operator-key.nix) ];
      };
      home-manager.users.marcos = {
        imports = [
          homeManager.dev
          homeManager.base
        ];
        home.stateVersion = config.system.stateVersion;
      };
      services.openssh.settings.AllowUsers = [ "marcos" ];
    };

  flake.modules.nixos.desktop = {
    imports = [ operator-login ];
    preservation.preserveAt."/persist".directories = [ home ];
  };

  flake.modules.nixos.kid-desktop.preservation.preserveAt."/persist".directories = [ home ];
}
