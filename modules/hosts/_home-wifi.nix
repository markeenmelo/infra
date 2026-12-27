{
  ssid,
  secret,
  key-mgmt,
}:
{ config, lib, ... }:
let
  template = "${lib.removeSuffix "-psk" secret}.env";
  variable = lib.toUpper (lib.replaceStrings [ "-" ] [ "_" ] secret);
in
{
  sops = {
    secrets.${secret}.restartUnits = [ "NetworkManager-ensure-profiles.service" ];
    templates.${template}.content = "${variable}='${config.sops.placeholder.${secret}}'";
  };
  networking.networkmanager.ensureProfiles = {
    environmentFiles = [ config.sops.templates.${template}.path ];
    profiles.${ssid} = {
      connection = {
        id = ssid;
        type = "wifi";
      };
      wifi = {
        inherit ssid;
        cloned-mac-address = "permanent";
      };
      ipv6.method = "disabled";
      wifi-security = {
        inherit key-mgmt;
        psk = "$" + variable;
      };
    };
  };
}
