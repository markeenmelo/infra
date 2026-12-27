{
  fleet.hosts.surface.module = {
    imports = [
      (import ../_home-wifi.nix {
        ssid = "MN-IoT";
        secret = "iot-wifi-psk";
        key-mgmt = "wpa-psk";
      })
    ];
    networking.networkmanager = {
      enable = true;
      wifi.powersave = false;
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
