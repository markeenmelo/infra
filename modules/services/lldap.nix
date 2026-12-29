{ config, ... }:
let
  inherit (config.flake.modules.nixos) postgresql;
  inherit (config.fleet) domain;
  port = 17170;
in
{
  flake.modules.nixos.lldap =
    { config, lib, ... }:
    let
      cfg = config.services.lldap;
    in
    {
      imports = [ postgresql ];
      sops.secrets.lldap-admin-password = {
        key = "lldap/admin-password";
        restartUnits = [ "lldap.service" ];
      };
      services.lldap = {
        enable = true;
        database.type = "postgresql";
        silenceForceUserPassResetWarning = true;
        environment.LLDAP_LDAP_USER_PASS_FILE = "%d/admin-password";
        settings = {
          ldap_host = "127.0.0.1";
          http_host = "127.0.0.1";
          http_port = port;
          http_url = "https://people.${domain}";
          ldap_base_dn = lib.concatMapStringsSep "," (part: "dc=${part}") (lib.splitString "." domain);
          ldap_user_email = "admin@${domain}";
        };
      };
      services.authelia.instances.main.settings.access_control.rules = [
        {
          domain = [ "people.${domain}" ];
          subject = [ "user:marcos" ];
          policy = "two_factor";
        }
      ];
      systemd.services.lldap.serviceConfig = {
        LoadCredential = [ "admin-password:${config.sops.secrets.lldap-admin-password.path}" ];
        Restart = "on-failure";
        RestartSec = 5;
      };
      preservation.preserveAt."/persist".directories = [
        (import ../hosts/_private-state.nix "lldap")
      ];
      fleet = {
        web.apps.people = {
          inherit port;
          forwardAuth = true;
        };
        loopbackGuards.lldap = {
          ports = [ cfg.settings.ldap_port ];
          users = [ config.nixflix.jellyfin.user ];
        };
      };
    };
}
