{ config, inputs, ... }:
let
  inherit (config.fleet) domain;
  port = 3003;
  group = "xuxulo";
  countries = [
    "CA"
    "US"
    "BR"
    "NL"
  ];
  players = {
    santhiago = "Santhiago";
    henrique = "Henrique";
    herlon = "Herlon";
    helio = "Helio";
  };
in
{
  flake.modules.nixos.xuxulo =
    { config, lib, ... }:
    {
      imports = [ inputs.xuxulo.nixosModules.default ];
      services.xuxulo = {
        enable = true;
        inherit port;
      };
      fleet = {
        people = lib.mkMerge [
          (lib.mapAttrs (_: displayname: {
            inherit displayname;
            oidc = false;
            groups = [ group ];
          }) players)
          {
            marcos.groups = [ group ];
            santhiago.groups = [ "keeper" ];
          }
        ];
        web.apps.xuxulo = {
          inherit port countries;
          public = true;
          forwardAuth = true;
        };
        web.apps.auth = {
          public = true;
          inherit countries;
        };
        loopbackGuards.xuxulo = {
          ports = [ port ];
          users = [ config.services.caddy.user ];
        };
      };
      services.authelia.instances.main.settings.access_control.rules = [
        {
          domain = [ "xuxulo.${domain}" ];
          subject = [ "user:marcos" ];
          policy = "two_factor";
        }
        {
          domain = [ "xuxulo.${domain}" ];
          subject = [ "group:${group}" ];
          policy = "one_factor";
        }
      ];
      preservation.preserveAt."/persist".directories = [
        {
          directory = "/var/lib/private/xuxulo";
          configureParent = true;
          parent.mode = "0700";
        }
      ];
    };
}
