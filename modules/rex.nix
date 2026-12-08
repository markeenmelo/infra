{
  config,
  inputs,
  lib,
  ...
}:
let
  operator = "tailscale:markeenmelo@github";
  inherit (config.fleet) rexPort;
in
{
  options.fleet.rexPort = lib.mkOption {
    type = lib.types.port;
    description = "Tailnet HTTPS port where Tailscale Serve hands each Rex host's login server to the operator's untagged devices; the `tofu` app hands it to `opentofu/tailscale` as `fleet.ports.rex`.";
  };
  config.fleet.rexPort = 7297;

  config.flake.modules.nixos.rex = {
    imports = [ inputs.rex.nixosModules.default ];
    services.rex.loginServer = {
      enable = true;
      accounts.marcos.principals = [ operator ];
      defaults.${operator} = "marcos";
      tailscaleServe = {
        enable = true;
        httpsPort = rexPort;
      };
    };
    services.openssh.extraConfig = ''
      Match User marcos
        AllowStreamLocalForwarding local
      Match all
    '';
  };

  config.flake.modules.nixos.operator-login.imports = [ config.flake.modules.nixos.rex ];

  config.flake.modules.homeManager.desktop =
    { pkgs, ... }:
    {
      home.packages = [ inputs.rex-rune.packages.${pkgs.stdenv.hostPlatform.system}.default ];
    };
}
