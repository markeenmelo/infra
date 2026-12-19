{ config, inputs, ... }:
let
  inherit (config.fleet) domain;
  name = "bastion";
  ocr = pkgs: pkgs.callPackage ../pkgs/open-code-review.nix { src = inputs.open-code-review; };
  repository = "marcos/infra";
  # derived from the first 16 characters of forgejo/runner-bastion in secrets/hosts/bastion.yaml
  uuid = "61393039-3962-6333-3832-356361396538";
in
{
  perSystem = { pkgs, ... }: {
    packages.open-code-review = ocr pkgs;
    checks.ocr-delegation =
      pkgs.runCommand "ocr-delegation"
        {
          nativeBuildInputs = [
            (ocr pkgs)
            pkgs.git
            pkgs.python3
          ];
        }
        ''
          export HOME=$TMPDIR
          python3 ${../assets/test-ocr.py}
          touch "$out"
        '';
  };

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
          (ocr pkgs)
          pkgs.python3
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
