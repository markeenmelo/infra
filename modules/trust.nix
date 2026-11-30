{ config, lib, ... }:
let
  words = lib.concatMapStringsSep " " toString;
  lines = text: lib.filter (line: line != "") (map lib.trim (lib.splitString "\n" text));
  set = lib.filterAttrs (_: value: value != { } && value != [ ] && value != "");
  reader =
    secret:
    "${if secret.owner != null then secret.owner else toString secret.uid}:${
      if secret.group != null then secret.group else toString secret.gid
    } ${secret.mode}";
  surface =
    system:
    let
      inherit (system.networking) firewall;
      sudo = lib.findFirst (sudo: sudo.enable) { extraRules = [ ]; } [
        system.security.sudo-rs
        system.security.sudo
      ];
    in
    set {
      users =
        lib.mapAttrs
          (
            _: user:
            set {
              groups = words user.extraGroups;
              keys = lib.concatStringsSep ", " user.openssh.authorizedKeys.keys;
            }
          )
          (
            lib.filterAttrs (
              _: user: user.openssh.authorizedKeys.keys != [ ] || lib.elem "wheel" user.extraGroups
            ) system.users.users
          );
      sudo = lib.listToAttrs (
        map (
          rule:
          lib.nameValuePair "${words (rule.users ++ map (group: "%${group}") rule.groups)} as ${rule.runAs}" (
            map (
              command: if lib.isString command then command else "${words command.options} ${command.command}"
            ) rule.commands
          )
        ) sudo.extraRules
      );
      nix = {
        trusted = words system.nix.settings.trusted-users;
        allowed = words system.nix.settings.allowed-users;
        substituters = words system.nix.settings.substituters;
        keys = words system.nix.settings.trusted-public-keys;
      };
      ssh = lib.optionalAttrs system.services.openssh.enable {
        root = system.services.openssh.settings.PermitRootLogin;
        password = system.services.openssh.settings.PasswordAuthentication;
        allow = words (system.services.openssh.settings.AllowUsers or [ ]);
      };
      firewall = set {
        tcp = words firewall.allowedTCPPorts;
        udp = words firewall.allowedUDPPorts;
        interfaces = lib.mapAttrs (
          _: interface: "tcp ${words interface.allowedTCPPorts} udp ${words interface.allowedUDPPorts}"
        ) firewall.interfaces;
        rules = lines firewall.extraInputRules;
      };
      nftables = lib.mapAttrs (
        _: table: builtins.substring 0 12 (builtins.hashString "sha256" table.content)
      ) (lib.filterAttrs (_: table: table.enable) system.networking.nftables.tables);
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
  trust = lib.mapAttrs (_: host: surface host.config) config.flake.nixosConfigurations;
  kept = lib.importJSON ./trust.json;
  stale = lib.filter (host: (kept.${host} or null) != (trust.${host} or null)) (
    lib.unique (lib.attrNames kept ++ lib.attrNames trust)
  );
in
{
  perSystem =
    { config, pkgs, ... }:
    {
      checks.trust = pkgs.runCommand "trust" { } (
        lib.throwIf (stale != [ ])
          "modules/trust.json no longer matches what ${words stale} evaluates to: run `just trust`, read the diff and commit it"
          "touch $out"
      );
      apps.trust = {
        meta.description = "trust: rewrite modules/trust.json from what every host evaluates to";
        program = pkgs.writeShellApplication {
          name = "trust";
          runtimeInputs = [
            pkgs.git
            config.formatter
          ];
          text = ''
            cd "$(git rev-parse --show-toplevel)"
            install -m 644 ${pkgs.writeText "trust.json" (builtins.toJSON trust)} modules/trust.json
            treefmt modules/trust.json
          '';
        };
      };
    };
}
