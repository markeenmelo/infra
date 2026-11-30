systems:
let
  inherit ((builtins.head (builtins.attrValues systems)).pkgs) lib;
  words = lib.concatMapStringsSep " " toString;
  lines = text: lib.filter (line: line != "") (map lib.trim (lib.splitString "\n" text));
  set = lib.filterAttrs (_: value: value != { } && value != [ ] && value != "");
  hash =
    value:
    builtins.substring 0 12 (
      builtins.hashString "sha256" (builtins.unsafeDiscardStringContext (builtins.toJSON value))
    );
  hashed = text: lib.optionalString (text != "") (hash text);
  reader =
    secret:
    "${if secret.owner != null then secret.owner else toString secret.uid}:${
      if secret.group != null then secret.group else toString secret.gid
    } ${secret.mode}";
  surface =
    system:
    let
      inherit (system.networking) firewall nftables;
      inherit (system.services) openssh;
      shown = lib.splitString " " "trusted-users allowed-users substituters trusted-public-keys";
      sudo =
        lib.findFirst (sudo: sudo.enable)
          {
            extraRules = [ ];
            extraConfig = "";
          }
          [
            system.security.sudo-rs
            system.security.sudo
          ];
      groups =
        name: user:
        lib.unique (
          user.extraGroups
          ++ lib.attrNames (lib.filterAttrs (_: group: lib.elem name group.members) system.users.groups)
        );
      password =
        user:
        lib.any (field: user.${field} != null && !lib.hasPrefix "!" user.${field}) (
          lib.filter (lib.hasInfix "assword") (lib.attrNames user)
        );
      login =
        name: user:
        lib.concatStringsSep "; " (
          lib.optional (groups name user != [ ]) "groups ${words (groups name user)}"
          ++ lib.optional (password user) "password"
          ++ map (key: "key ${key}") user.openssh.authorizedKeys.keys
          ++ map (file: "key file ${baseNameOf file}") user.openssh.authorizedKeys.keyFiles
        );
    in
    set {
      users = lib.mapAttrs login (
        lib.filterAttrs (
          name: user:
          user.openssh.authorizedKeys.keys != [ ]
          || user.openssh.authorizedKeys.keyFiles != [ ]
          || password user
          || lib.elem "wheel" (groups name user)
        ) system.users.users
      );
      sudo = set (
        lib.listToAttrs (
          map (
            rule:
            lib.nameValuePair "${words (rule.users ++ map (group: "%${group}") rule.groups)} as ${rule.runAs}" (
              lib.concatMapStringsSep "; " (
                command: if lib.isString command then command else "${words command.options} ${command.command}"
              ) rule.commands
            )
          ) sudo.extraRules
          ++ [ (lib.nameValuePair "extra" (hashed sudo.extraConfig)) ]
        )
      );
      polkit = hashed system.security.polkit.extraConfig;
      nix = lib.listToAttrs (
        map (name: lib.nameValuePair name (words system.nix.settings.${name})) shown
        ++ [
          (lib.nameValuePair "rest" (hash [
            (removeAttrs system.nix.settings shown)
            system.nix.extraOptions
          ]))
        ]
      );
      ssh = lib.optionalString openssh.enable "allow ${
        if openssh.settings.AllowUsers == null then "*" else words openssh.settings.AllowUsers
      }; root ${openssh.settings.PermitRootLogin}; password ${lib.boolToString openssh.settings.PasswordAuthentication}; keys ${
        words (
          openssh.authorizedKeysFiles
          ++ lib.optional openssh.authorizedKeysInHomedir "~/.ssh/authorized_keys"
          ++ lib.optional (openssh.authorizedKeysCommand != "none") openssh.authorizedKeysCommand
        )
      }";
      firewall = set {
        tcp = words firewall.allowedTCPPorts;
        udp = words firewall.allowedUDPPorts;
        interfaces = lib.mapAttrs (
          _: interface: "tcp ${words interface.allowedTCPPorts} udp ${words interface.allowedUDPPorts}"
        ) firewall.interfaces;
        rules = lines firewall.extraInputRules;
        rest = hash [
          firewall.enable
          firewall.trustedInterfaces
          firewall.allowedTCPPortRanges
          firewall.allowedUDPPortRanges
          firewall.extraCommands
        ];
      };
      nftables = set (
        lib.listToAttrs (
          lib.mapAttrsToList (name: table: lib.nameValuePair name (hash table.content)) (
            lib.filterAttrs (_: table: table.enable) nftables.tables
          )
          ++ [ (lib.nameValuePair "ruleset" (hashed "${nftables.ruleset}${toString nftables.rulesetFile}")) ]
        )
      );
      secrets = lib.mapAttrs (_: words) (
        lib.groupBy' (names: secret: names ++ [ secret.name ]) [ ] reader (
          lib.filter (
            secret:
            !lib.elem (reader secret) [
              "root:root 0400"
              "0:0 0400"
            ]
          ) (lib.attrValues (system.sops.secrets or { }))
        )
      );
      tailscale = words (
        system.services.tailscale.extraUpFlags ++ system.services.tailscale.extraSetFlags
      );
      shares = map (
        share:
        "${share.source} at ${share.mountPoint}${lib.optionalString (share.readOnly or false) " read-only"}"
      ) (system.microvm.shares or [ ]);
      guests = lib.mapAttrs (_: guest: surface guest.config.config) (system.microvm.vms or { });
    };
in
lib.mapAttrs (_: host: surface host.config) systems
