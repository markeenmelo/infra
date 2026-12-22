{ config, lib, ... }:
let
  ranges = import ./_private-ranges.nix;
  blocks =
    rule: verdict:
    map (
      range: ''${rule} ip daddr \{[^}]*(^|[ {,])${lib.escapeRegex range}([,} ])[^}]*\} ${verdict}''
    ) ranges;
  guest = [
    ''iifname "[^"]+" drop''
    ''iifname "[^"]+" meta nfproto ipv6 drop''
    ''oifname "[^"]+" ct state new drop''
    ''iifname "[^"]+" oifname "tailscale0" drop''
  ]
  ++ blocks ''iifname "[^"]+"'' "drop";
  rules = {
    agents = guest;
    hermes = guest;
    arr = [
      ''oifname "[^"]+-br" drop''
      ''iifname "[^"]+-br" drop''
      ''iifname "[^"]+-br" ct state new drop''
      ''ct state new oifname "[^"]+-br" meta skuid != \{ [^}]+ \} reject''
    ];
    podman-forward = [ ''oifname "podman0" ct state new drop'' ];
    build-egress = blocks "[^#]+" "reject" ++ [
      "[^#]+ meta nfproto ipv6 ip6 daddr != ::1 reject"
      ''[^#]+ oifname "lo" reject''
    ];
    runner-loopback = [ ''[^#]+ oifname "lo" reject'' ];
    minuspod-claude = [
      "meta skuid [0-9]+-[0-9]+ reject"
      ''meta skuid [0-9]+ oifname "lo" reject''
    ];
    vpn-exit = blocks ''ip saddr \{ [^}]+ \}'' "drop";
  };
  needed =
    nixos:
    let
      inherit (nixos) config;
    in
    lib.filterAttrs (_: need: need) {
      agents = config.microvm.vms or { } ? agents;
      hermes = config.microvm.vms or { } ? hermes;
      arr = config.fleet.web.clients or { } ? arr-namespace;
      podman-forward = config.virtualisation.oci-containers.containers or { } ? wallos;
      build-egress = config.services.forgejo-runner.instances or { } != { };
      runner-loopback = config.services.forgejo-runner.instances or { } != { };
      minuspod-claude = config.virtualisation.oci-containers.containers or { } ? minuspod-claude;
      vpn-exit = config.vpnNamespaces or { } ? pvca;
    };
in
{
  flake.checks =
    import ./_host-checks.nix { inherit config lib; } "confinement" (nixos: needed nixos != { })
      (
        _: nixos:
        nixos.pkgs.runCommand "confinement" { } (
          lib.concatStrings (
            lib.mapAttrsToList (
              table: _:
              let
                settings = nixos.config.networking.nftables.tables.${table} or null;
              in
              if settings == null then
                ''
                  echo "nftables table ${table} is missing" >&2
                  exit 1
                ''
              else
                lib.concatMapStrings (pattern: ''
                  grep -qE ${lib.escapeShellArg "^[[:space:]]*${pattern}[[:space:]]*$"} ${nixos.pkgs.writeText table settings.content} || {
                    printf 'nftables table %s lost a rule matching: %s\n' ${table} ${lib.escapeShellArg pattern} >&2
                    exit 1
                  }
                '') rules.${table}
            ) (needed nixos)
          )
          + "touch $out\n"
        )
      );
}
