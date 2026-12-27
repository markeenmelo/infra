{
  fleet.hosts.inspiron.module =
    { lib, ... }:
    {
      imports = [
        (import ../_home-wifi.nix {
          ssid = "MN-Kids";
          secret = "kids-wifi-psk";
          key-mgmt = "sae";
        })
      ];
      networking.networkmanager = {
        enable = true;
        unmanaged = lib.mkForce [ "except:type:wifi" ];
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
