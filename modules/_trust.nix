systems:
let
  inherit ((builtins.head (builtins.attrValues systems)).pkgs) lib;
  empty =
    value:
    lib.elem value [
      { }
      [ ]
      ""
      null
    ];
  hash =
    value:
    builtins.substring 0 16 (
      builtins.hashString "sha256" (builtins.unsafeDiscardStringContext (builtins.toJSON value))
    );
  inRepo =
    value:
    let
      found = builtins.match "/nix/store/[^/]+/(.*)" (toString value);
    in
    if lib.isPath value && found != null then builtins.head found else value;
  units =
    fields:
    lib.mapAttrs (_: unit: lib.mapAttrs (_: inRepo) (lib.getAttrs (lib.splitString " " fields) unit));
  surface =
    system:
    let
      inherit (system.networking) firewall nftables;
      inherit (system.services) openssh;
      sudo = if system.security.sudo-rs.enable then system.security.sudo-rs else system.security.sudo;
      ports = lib.getAttrs [
        "allowedTCPPorts"
        "allowedUDPPorts"
        "allowedTCPPortRanges"
        "allowedUDPPortRanges"
      ];
      login = name: user: {
        groups = lib.unique (
          [ user.group ]
          ++ user.extraGroups
          ++ lib.attrNames (lib.filterAttrs (_: group: lib.elem name group.members) system.users.groups)
        );
        password = lib.filterAttrs (field: value: lib.hasInfix "assword" field && value != null) user;
        inherit (user.openssh.authorizedKeys) keys keyFiles;
        inherit (user.openssh) authorizedPrincipals;
      };
    in
    {
      groups = lib.mapAttrs (name: user: (login name user).groups) system.users.users;
      ids = {
        inherit (system.users) enforceIdUniqueness;
        users = lib.mapAttrs (_: user: user.uid) system.users.users;
        groups = lib.mapAttrs (_: group: group.gid) system.users.groups;
      };
      users = lib.filterAttrs (
        _: user:
        lib.elem "wheel" user.groups
        || lib.any (field: user.${field} != { } && user.${field} != [ ]) (
          lib.splitString " " "password keys keyFiles authorizedPrincipals"
        )
      ) (lib.mapAttrs login system.users.users);
      auth = {
        inherit (system.users) mutableUsers allowNoPasswordLogin;
        inherit (system.services.displayManager) autoLogin;
        getty = system.services.getty.autologinUser;
        greetd = lib.optionalAttrs system.services.greetd.enable system.services.greetd.settings;
        pam = lib.mapAttrs (_: service: service.text) system.security.pam.services;
      };
      sudo = lib.optionalString sudo.enable sudo.configFile;
      polkit = system.security.polkit.extraConfig;
      wrappers = lib.mapAttrs (_: wrapper: removeAttrs wrapper [ "enable" ]) (
        lib.filterAttrs (_: wrapper: wrapper.enable) system.security.wrappers
      );
      nix = { inherit (system.nix) settings extraOptions; };
      ssh = lib.optionalAttrs openssh.enable {
        inherit (openssh)
          settings
          extraConfig
          ports
          listenAddresses
          authorizedKeysFiles
          authorizedKeysInHomedir
          authorizedKeysCommand
          authorizedKeysCommandUser
          ;
      };
      firewall = {
        inherit (firewall)
          enable
          trustedInterfaces
          extraCommands
          extraStopCommands
          extraInputRules
          extraForwardRules
          filterForward
          allowPing
          checkReversePath
          ;
        ports = ports firewall;
        interfaces = lib.mapAttrs (_: ports) firewall.interfaces;
      };
      inherit (system.networking) nat;
      web = lib.optionalAttrs system.services.caddy.enable {
        inherit (system.services.caddy) globalConfig extraConfig;
        hosts = lib.mapAttrs (
          _: host:
          lib.getAttrs (lib.splitString " " "hostName extraConfig listenAddresses serverAliases") host
        ) system.services.caddy.virtualHosts;
        access = lib.mapAttrs (_: instance: instance.settings.access_control or { }) (
          system.services.authelia.instances or { }
        );
      };
      forwarding = lib.filterAttrs (name: _: lib.hasInfix "forward" name) system.boot.kernel.sysctl;
      nftables = {
        inherit (nftables) enable ruleset rulesetFile;
        tables = lib.mapAttrs (_: table: table.content) (
          lib.filterAttrs (_: table: table.enable) nftables.tables
        );
      };
      etc = lib.listToAttrs (
        map
          (
            entry:
            lib.nameValuePair entry.target {
              inherit (entry)
                source
                mode
                user
                group
                ;
            }
          )
          (
            lib.filter (
              entry:
              entry.enable
              && lib.any (prefix: lib.hasPrefix prefix entry.target) (
                lib.splitString " " "ssh/ sudoers doas pam.d/ polkit-1/ security/ nix/ greetd/ ssl/"
              )
            ) (lib.attrValues system.environment.etc)
          )
      );
      secrets = units "owner uid group gid mode path key format sopsFile" (system.sops.secrets or { });
      templates = units "owner uid group gid mode path content file" (system.sops.templates or { });
      tailscale = {
        inherit (system.services.tailscale)
          extraUpFlags
          extraSetFlags
          extraDaemonFlags
          authKeyFile
          permitCertUid
          useRoutingFeatures
          ;
      };
      initrd = lib.optionalAttrs system.boot.initrd.network.ssh.enable {
        ssh = lib.getAttrs (lib.splitString " " "port shell authorizedKeys authorizedKeyFiles hostKeys extraConfig") system.boot.initrd.network.ssh;
        users = system.boot.initrd.systemd.users;
      };
      shares = system.microvm.shares or [ ];
    };
  clear = lib.listToAttrs (
    lib.concatLists (
      lib.mapAttrsToList (
        name: host:
        [ (lib.nameValuePair name (surface host.config)) ]
        ++ lib.mapAttrsToList (guest: vm: lib.nameValuePair "${name}/${guest}" (surface vm.config.config)) (
          host.config.microvm.vms or { }
        )
      ) systems
    )
  );
in
{
  inherit clear;
  hashed = lib.mapAttrs (
    _: categories: lib.mapAttrs (_: hash) (lib.filterAttrs (_: value: !empty value) categories)
  ) clear;
}
