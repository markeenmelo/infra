{ config, inputs, ... }:
let
  inherit (config.fleet) domain;
  # each uuid is derived from the first 16 characters of forgejo/runner-NAME in secrets/hosts/bastion.yaml
  runners = {
    bastion = {
      uuid = "61393039-3962-6333-3832-356361396538";
      uid = 367;
      scope = "marcos/infra";
      capacity = 4;
      memory = "40%";
      cache = "forgejo-runner";
      claude = true;
    };
    projects = {
      uuid = "64343332-3036-6661-3034-306331386632";
      uid = 374;
      scope = "marcos";
      capacity = 1;
      memory = "15%";
      cache = "forgejo-runner-projects";
      claude = false;
    };
  };
  unit = name: "forgejo-runner-${name}";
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
      private = import ../operating/_private-ranges.nix;
      forEach = f: lib.mapAttrs' (name: runner: lib.nameValuePair (unit name) (f name runner)) runners;
      secret = name: config.sops.secrets.${unit name}.path;
      uids = lib.concatMapStringsSep ", " (runner: toString runner.uid) (lib.attrValues runners);
    in
    {
      sops.secrets = forEach (
        name: _: {
          key = "forgejo/runner-${name}";
          restartUnits = [
            "forgejo.service"
            "${unit name}.service"
          ];
        }
      );
      nix.settings.allowed-users = map unit (lib.attrNames runners);
      assertions = [
        {
          assertion = config.networking.nftables.tables ? build-egress;
          message = "forgejo-runner: the fixed-output builds its jobs ask for are confined by builder.nix's build-egress table; import builder on this host.";
        }
      ];
      users.users = forEach (
        name: runner: {
          isSystemUser = true;
          group = unit name;
          inherit (runner) uid;
        }
      );
      users.groups = forEach (_: runner: { gid = runner.uid; });
      networking.nftables.tables.runner-loopback = {
        family = "inet";
        content =
          let
            jobs = "meta skuid { ${uids} }";
          in
          ''
            chain output {
              type filter hook output priority -150; policy accept;
              ${jobs} oifname "lo" ct state established,related accept
              ${jobs} oifname "lo" ip daddr 127.0.0.53 meta l4proto { tcp, udp } th dport 53 accept
              ${jobs} oifname "lo" tcp dport 443 accept
              ${jobs} oifname "lo" reject
            }
          '';
      };
      services.forgejo-runner.instances = lib.mapAttrs (name: runner: {
        enable = true;
        settings = {
          log.level = "info";
          runner = {
            inherit (runner) capacity;
            timeout = "6h";
            labels = [ "${name}:host" ];
          };
          cache.enabled = false;
          host.workdir_parent = "/var/cache/${runner.cache}";
          server.connections.forgejo = {
            url = "https://git.${domain}/";
            inherit (runner) uuid;
          };
        };
        secrets.server.connections.forgejo.token_url = secret name;
        hostPackages = [
          config.nix.package
        ]
        ++
          lib.optional runner.claude
            inputs.llm-agents.packages.${pkgs.stdenv.hostPlatform.system}.claude-code
        ++ [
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
      }) runners;
      systemd.services = lib.mkMerge [
        {
          tailscaled.serviceConfig.RuntimeDirectoryPreserve = true;
          forgejo = {
            serviceConfig.LoadCredential = lib.mapAttrsToList (
              name: _: "runner-${name}:${secret name}"
            ) runners;
            preStart = lib.mkAfter (
              lib.concatStrings (
                lib.mapAttrsToList (name: runner: ''
                  ${lib.getExe config.services.forgejo.package} forgejo-cli actions register --secret-file "$CREDENTIALS_DIRECTORY/runner-${name}" --name ${name} --scope ${runner.scope} >/dev/null ||
                    echo "forgejo: registering the ${name} runner failed" >&2
                '') runners
              )
            );
          };
        }
        (forEach (
          name: runner: {
            wantedBy = [ "forgejo.service" ];
            after = [
              "forgejo.service"
              "tailscaled.service"
            ];
            partOf = [ "forgejo.service" ];
            bindsTo = [ "forgejo.service" ];
            serviceConfig = lib.mergeAttrsList [
              (import ./_sandboxed-service.nix)
              {
                CacheDirectory = runner.cache;
                ExecPaths = [ "/var/cache/${runner.cache}" ];
                OOMPolicy = "continue";
                OOMScoreAdjust = 500;
                MemoryMax = runner.memory;
                MemorySwapMax = 0;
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
                RestrictAddressFamilies = [
                  "AF_UNIX"
                  "AF_INET"
                  "AF_INET6"
                  "AF_NETLINK"
                ];
                SystemCallFilter = [
                  "@system-service"
                  "~@keyring"
                ];
                SystemCallErrorNumber = "EPERM";
                DynamicUser = lib.mkForce false;
                User = unit name;
                Group = unit name;
                InaccessiblePaths = [ "/run/tailscale" ];
                IPAddressAllow = "localhost";
                IPAddressDeny = private ++ [ "::/0" ];
              }
            ];
          }
        ))
      ];
    };
}
