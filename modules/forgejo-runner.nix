{ config, ... }:
let
  inherit (config.fleet) domain;
  name = "bastion";
  repository = "marcos/infra";
  # derived from the first 16 characters of forgejo/runner-bastion in secrets/hosts/bastion.yaml
  uuid = "61393039-3962-6333-3832-356361396538";
in
{
  flake.modules.nixos.forgejo-runner =
    {
      config,
      lib,
      pkgs,
      ...
    }:
    let
      secret = config.sops.secrets."forgejo-runner-${name}".path;
      unit = "forgejo-runner-${name}";
      private = import ./_private-ranges.nix;
    in
    {
      nixpkgs.config.allowUnfreePackages = [ "claude-code" ];
      sops.secrets."forgejo-runner-${name}" = {
        key = "forgejo/runner-${name}";
        restartUnits = [
          "forgejo.service"
          "${unit}.service"
        ];
      };
      nix.settings.allowed-users = [ unit ];
      users.users.${unit} = {
        isSystemUser = true;
        group = unit;
        uid = 367;
      };
      users.groups.${unit}.gid = 367;
      networking.nftables.tables.runner-loopback = {
        family = "inet";
        content =
          let
            runner = "meta skuid ${toString config.users.users.${unit}.uid}";
          in
          ''
            chain output {
              type filter hook output priority -150; policy accept;
              ${runner} oifname "lo" ct state established,related accept
              ${runner} oifname "lo" ip daddr 127.0.0.53 meta l4proto { tcp, udp } th dport 53 accept
              ${runner} oifname "lo" tcp dport 443 accept
              ${runner} oifname "lo" reject
            }
          '';
      };
      systemd.services.forgejo = {
        serviceConfig.LoadCredential = [ "runner-${name}:${secret}" ];
        preStart = lib.mkAfter ''
          ${lib.getExe config.services.forgejo.package} forgejo-cli actions register --secret-file "$CREDENTIALS_DIRECTORY/runner-${name}" --name ${name} --scope ${repository} >/dev/null ||
            echo "forgejo: registering the ${name} runner failed" >&2
        '';
      };
      services.forgejo-runner.instances.${name} = {
        enable = true;
        settings = {
          log.level = "info";
          runner = {
            capacity = 4;
            timeout = "6h";
            labels = [ "${name}:host" ];
          };
          cache.enabled = false;
          host.workdir_parent = "/var/cache/forgejo-runner";
          server.connections.forgejo = {
            url = "https://git.${domain}/";
            inherit uuid;
          };
        };
        secrets.server.connections.forgejo.token_url = secret;
        hostPackages = [
          config.nix.package
          pkgs.claude-code
          pkgs.bash
          pkgs.coreutils
          pkgs.curl
          pkgs.diffutils
          pkgs.findutils
          pkgs.gawk
          pkgs.git
          pkgs.gnugrep
          pkgs.gnused
          pkgs.jaq
        ];
      };
      systemd.services.${unit} = {
        wantedBy = [ "forgejo.service" ];
        after = [ "forgejo.service" ];
        partOf = [ "forgejo.service" ];
        bindsTo = [ "forgejo.service" ];
        serviceConfig = {
          CacheDirectory = "forgejo-runner";
          ExecPaths = [ "/var/cache/forgejo-runner" ];
          OOMPolicy = "continue";
          RestartSec = lib.mkForce 30;
          Nice = 10;
          IOSchedulingClass = "idle";
          PrivateTmp = true;
          ProtectSystem = "strict";
          ProtectHome = true;
          NoNewPrivileges = true;
          RemoveIPC = true;
          CacheDirectoryMode = "0700";
          StateDirectoryMode = "0700";
          RestrictSUIDSGID = true;
          DynamicUser = lib.mkForce false;
          User = unit;
          Group = unit;
          IPAddressAllow = "localhost";
          IPAddressDeny = private ++ [ "::/0" ];
        };
      };
      networking.nftables.tables.build-egress = {
        family = "inet";
        content = ''
          chain output {
            type filter hook output priority -150; policy accept;
            meta skgid ${toString config.users.groups.nixbld.gid} ip daddr { ${lib.concatStringsSep ", " private} } reject
            meta skgid ${toString config.users.groups.nixbld.gid} meta nfproto ipv6 ip6 daddr != ::1 reject
          }
        '';
      };
    };
}
