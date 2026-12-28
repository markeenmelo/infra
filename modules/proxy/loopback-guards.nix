{
  flake.modules.nixos.base =
    { config, lib, ... }:
    let
      guards = config.fleet.loopbackGuards;
    in
    {
      options.fleet.loopbackGuards = lib.mkOption {
        default = { };
        description = "Local ports that answer without authentication, by owner: an nftables output rule rejects connections to them from this host's own processes unless they run as one of `users`.";
        type = lib.types.attrsOf (
          lib.types.submodule {
            options = {
              ports = lib.mkOption {
                type = lib.types.listOf lib.types.port;
                description = "Ports to guard.";
              };
              protocol = lib.mkOption {
                type = lib.types.enum [
                  "tcp"
                  "udp"
                ];
                default = "tcp";
                description = "Transport the ports listen on.";
              };
              interface = lib.mkOption {
                type = lib.types.strMatching "[A-Za-z0-9_.-]{1,15}";
                default = "lo";
                description = "Interface the guarded connections leave by: `lo` for this host's own addresses, a MicroVM's tap for its guest's.";
              };
              users = lib.mkOption {
                type = lib.types.listOf lib.types.str;
                description = "Accounts whose processes may still connect; empty refuses every local process.";
              };
            };
          }
        );
      };
      config = lib.mkIf (guards != { }) {
        assertions =
          let
            claims = lib.concatLists (
              lib.mapAttrsToList (
                owner: guard:
                map (port: "${guard.interface}/${guard.protocol}/${toString port} by ${owner}") (
                  lib.unique guard.ports
                )
              ) guards
            );
            clashes = lib.filter (
              claim:
              lib.count (
                other: lib.head (lib.splitString " " other) == lib.head (lib.splitString " " claim)
              ) claims > 1
            ) claims;
            unpinned = lib.filter (user: config.users.users.${user}.uid == null) (
              lib.concatMap (guard: guard.users) (lib.attrValues guards)
            );
          in
          [
            {
              assertion = clashes == [ ];
              message = "Two loopback guards claim the same port: ${lib.concatStringsSep ", " clashes}";
            }
            {
              assertion = unpinned == [ ];
              message = "Loopback guards match users by uid, so each needs a pinned one: ${lib.concatStringsSep ", " unpinned}";
            }
          ];
        networking.nftables.tables.loopback-guards = {
          family = "inet";
          content = ''
            chain output {
              type filter hook output priority -150; policy accept;
              ${lib.concatStrings (
                lib.mapAttrsToList (
                  _: guard:
                  ''oifname "${guard.interface}" ${guard.protocol} dport { ${
                    lib.concatMapStringsSep ", " toString guard.ports
                  } } ''
                  +
                    lib.optionalString (guard.users != [ ])
                      "meta skuid != { ${
                        lib.concatMapStringsSep ", " (user: toString config.users.users.${user}.uid) guard.users
                      } } "
                  + "reject\n"
                ) guards
              )}
            }
          '';
        };
      };
    };
}
