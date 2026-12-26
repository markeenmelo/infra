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
  systemd.services = {
    "${name}-state" = {
      description = "Create the ${name} MicroVM's state directory on its dataset";
      requiredBy = [ "install-microvm-${name}.service" ];
      before = [ "install-microvm-${name}.service" ];
      unitConfig.RequiresMountsFor = config.microvm.stateDir;
      restartIfChanged = false;
      serviceConfig = {
        Type = "oneshot";
        RemainAfterExit = true;
        ExecStart = "${lib.getExe' config.systemd.package "systemd-tmpfiles"} --create --prefix=${config.microvm.stateDir}/${name}";
      };
    };
    "microvm@${name}" = {
      requires = [
        "install-microvm-${name}.service"
        "nftables.service"
      ];
      after = [ "nftables.service" ];
      serviceConfig = {
        CPUWeight = 50;
        UMask = "0077";
      };
    };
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
        iifname "${tap}" ip daddr { ${import ../operating/_local-destinations.nix lib} } drop
        iifname "${tap}" oifname "${config.services.tailscale.interfaceName}" drop
      ${lib.concatMapStrings (rule: "  ${rule}\n") forward}}
      chain postrouting {
        type nat hook postrouting priority srcnat; policy accept;
        iifname "${tap}" masquerade
      }
    '';
  };
}
