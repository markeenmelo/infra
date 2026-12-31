{ config, inputs, ... }:
let
  name = "claude-local";
  uid = 375;
  home = "/var/lib/${name}";
  login = "/var/lib/claude-login";
  inherit (config.fleet.hosts.bastion) lan;
in
{
  flake.modules.nixos.desktop =
    {
      config,
      lib,
      pkgs,
      ...
    }:
    let
      own = "meta skuid ${toString uid}";
      properties = {
        User = name;
        WorkingDirectory = home;
        StateDirectory = "${name} ${baseNameOf login}";
        StateDirectoryMode = "0700";
        UMask = "0077";
        Requires = "nftables.service";
        After = "nftables.service";
        InaccessiblePaths = "/run/tailscale /run/cups /run/dbus";
        NoNewPrivileges = true;
        PrivateTmp = true;
        ProtectHome = true;
        ProtectProc = "invisible";
        ProtectSystem = "strict";
      };
      environment = {
        ADB_SERVER_SOCKET = "localfilesystem:${home}/adb.sock";
        CLAUDE_SECURESTORAGE_CONFIG_DIR = login;
        PATH = "${
          lib.makeBinPath [
            pkgs.android-tools
            pkgs.jaq
          ]
        }:/run/current-system/sw/bin";
        SHELL = lib.getExe pkgs.bashInteractive;
      };
    in
    {
      users = {
        users.${name} = {
          inherit home uid;
          isSystemUser = true;
          group = name;
        };
        groups.${name} = { };
      };
      environment.systemPackages = [
        (pkgs.writeShellApplication {
          inherit name;
          text = ''
            exec sudo ${lib.getExe' config.systemd.package "systemd-run"} --pty --quiet --collect --expand-environment=no \
              ${
                lib.escapeShellArgs (
                  lib.mapAttrsToList (
                    key: value: "--property=${key}=${if value == true then "yes" else value}"
                  ) properties
                  ++ lib.mapAttrsToList (key: value: "--setenv=${key}=${value}") environment
                )
              } \
              -- ${lib.getExe inputs.llm-agents.packages.${pkgs.stdenv.hostPlatform.system}.claude-code} "$@"
          '';
        })
      ];
      systemd.tmpfiles.rules = [
        "d ${home} 0700 ${name} ${name} -"
        ''f ${home}/.claude.json 0600 ${name} ${name} - {"hasCompletedOnboarding":true}''
      ];
      systemd.services.tailscaled.serviceConfig.RuntimeDirectoryPreserve = true;
      services.udev.extraRules = ''
        SUBSYSTEM=="usb", ENV{ID_DEBUG_APPLIANCE}=="android", GROUP="${name}", MODE="0660"
      '';
      networking.nftables.tables.${name} = {
        family = "inet";
        content = ''
          chain output {
            type filter hook output priority -150; policy accept;
            ${own} meta nfproto ipv6 reject
            ${own} oifname "lo" ip daddr 127.0.0.53 meta l4proto { tcp, udp } th dport 53 accept
            ${own} ip daddr ${lan.gateway} tcp dport 443 accept
            ${own} ip daddr ${lan.routes.iot} tcp dport 5555 accept
            ${own} ip daddr { ${lib.concatStringsSep ", " (import ../operating/_private-ranges.nix)} } reject
            ${own} oifname "lo" reject
          }
        '';
      };
      preservation.preserveAt."/persist".directories = [
        {
          directory = login;
          user = name;
          group = name;
          mode = "0700";
        }
      ];
    };
}
