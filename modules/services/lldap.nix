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
        environment.LLDAP_LDAP_USER_PASS_FILE = "%d/admin-password";
        settings = {
          ldap_host = "127.0.0.1";
          http_host = "127.0.0.1";
          http_port = port;
          http_url = "https://people.${domain}";
          ldap_base_dn = lib.concatMapStringsSep "," (part: "dc=${part}") (lib.splitString "." domain);
          ldap_user_email = "admin@${domain}";
          force_ldap_user_pass_reset = "always";
        };
      };
      systemd.services.lldap.serviceConfig.LoadCredential = [
        "admin-password:${config.sops.secrets.lldap-admin-password.path}"
      ];
      preservation.preserveAt."/persist".directories = [
        (import ../hosts/_private-state.nix "lldap")
      ];
      fleet = {
        web.apps.people = { inherit port; };
        loopbackGuards.lldap = {
          ports = [ cfg.settings.ldap_port ];
          users = [ config.nixflix.jellyfin.user ];
        };
      };
    };
}
