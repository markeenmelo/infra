{
  fleet.hosts.surface.module =
    { config, ... }:
    {
      sops = {
        secrets.iot-wifi-psk.restartUnits = [ "NetworkManager-ensure-profiles.service" ];
        templates."iot-wifi.env".content = "IOT_WIFI_PSK='${config.sops.placeholder.iot-wifi-psk}'";
      };
      networking.networkmanager = {
        enable = true;
        wifi.powersave = false;
        ensureProfiles = {
          environmentFiles = [ config.sops.templates."iot-wifi.env".path ];
          profiles.MN-IoT = {
            connection = {
              id = "MN-IoT";
              type = "wifi";
            };
            wifi = {
              ssid = "MN-IoT";
              cloned-mac-address = "permanent";
            };
            ipv6.method = "disabled";
            wifi-security = {
              key-mgmt = "wpa-psk";
              psk = "$IOT_WIFI_PSK";
            };
          };
        };
      };
      services.tailscale = {
        extraUpFlags = [
          "--reset"
          "--accept-dns=false"
        ];
        extraSetFlags = [ "--accept-dns=false" ];
      };
    };
}
