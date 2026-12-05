{ config, ... }:
{
  flake.modules.nixos.herdr-core =
    { pkgs, ... }:
    {
      environment.systemPackages = [ pkgs.herdr-core ];
      users.users.marcos.linger = true;
    };

  flake.modules.nixos.operator-login.imports = [ config.flake.modules.nixos.herdr-core ];
}
