{
  inputs,
  name,
  tap,
  hostAddress,
  sets ? "",
  forward ? [ ],
}:
{ config, lib, ... }:
{
  imports = [ inputs.microvm.nixosModules.host ];
  microvm.host.installCommand = false;
  boot.kernel.sysctl."net.ipv4.conf.all.forwarding" = lib.mkDefault true;
  systemd.network.networks."20-${name}" = {
    matchConfig.Name = tap;
    address = [ "${hostAddress}/24" ];
    networkConfig = {
      IPv6AcceptRA = false;
      LinkLocalAddressing = "no";
    };
    linkConfig.RequiredForOnline = "no";
  };
  networking.nftables.tables.${name} = {
    family = "inet";
    content = ''
      ${sets}chain input {
        type filter hook input priority -10; policy accept;
        iifname "${tap}" ct state established,related accept
        iifname "${tap}" drop
      }
      chain forward {
        type filter hook forward priority -10; policy accept;
        iifname "${tap}" meta nfproto ipv6 drop
        oifname "${tap}" ct state new drop
        iifname "${tap}" ip daddr { ${import ./_local-destinations.nix lib} } drop
        iifname "${tap}" oifname "${config.services.tailscale.interfaceName}" drop
      ${lib.concatMapStrings (rule: "  ${rule}\n") forward}}
      chain postrouting {
        type nat hook postrouting priority srcnat; policy accept;
        iifname "${tap}" masquerade
      }
    '';
  };
}
