{ inputs, ... }:
let
  box = import ./_guest.nix inputs (import ./_hermes.nix);
  hostSecrets = "/run/hermes-secrets";
  guestSecrets = "/host-secrets";
  secrets = [
    "env"
    "auth"
  ];

  guest =
    {
      config,
      lib,
      pkgs,
      ...
    }:
    let
      cfg = config.services.hermes-agent;
      hermes = inputs.llm-agents.packages.${pkgs.stdenv.hostPlatform.system}.hermes-agent;
      module = (lib.importJSON ../.tack/pins.lock.json).hermes-agent.version;
    in
    {
      imports = [
        box.guest
        inputs.hermes-agent.nixosModules.default
      ];
      assertions = [
        {
          assertion = lib.versions.majorMinor hermes.version == lib.versions.majorMinor module;
          message = "llm-agents has Hermes ${hermes.version}, but the hermes-agent pin, whose NixOS module runs it, is at ${module}; move both to one minor release";
        }
      ];

      microvm = {
        vcpu = 2;
        mem = 4096;
        volumes = [
          {
            image = "var.img";
            label = "var";
            mountPoint = "/var/lib";
            size = 16 * 1024;
          }
        ];
        shares = [
          {
            proto = "virtiofs";
            tag = "secrets";
            source = hostSecrets;
            mountPoint = guestSecrets;
            readOnly = true;
          }
        ];
      };
      fileSystems = {
        "/var/lib".neededForBoot = true;
        ${guestSecrets} = {
          neededForBoot = true;
          options = [
            "nosuid"
            "nodev"
            "noexec"
          ];
        };
      };

      services.hermes-agent = {
        enable = true;
        # shortcut: upstream's module renders its config with the package's hermesVenv, which only upstream's own package has; this points it at llm-agents' cached build, drop once llm-agents ships a module or upstream publishes a cache
        package = lib.extendDerivation true {
          hermesVenv = pkgs.writeShellScriptBin "python3" ''
            PYTHONPATH=${hermes.unwrapped}/${hermes.unwrapped.python.sitePackages} exec ${hermes.pythonEnv}/bin/python3 "$@"
          '';
        } hermes;
        settings = {
          model = {
            provider = "openai-codex";
            default = "gpt-6-astra";
          };
          unauthorized_dm_behavior = "ignore";
          auth.adopt_external_logins = false;
          updates.check = false;
          browser = {
            executable_path = lib.getExe pkgs.chromium;
            user_data_dir = "${cfg.stateDir}/.hermes/browser-profile";
          };
        };
        environmentFiles = [ "${guestSecrets}/env" ];
      };

      systemd.services.hermes-auth = {
        description = "Give Hermes the ChatGPT sign-in bastion holds when it changed";
        requiredBy = [ "hermes-agent.service" ];
        before = [ "hermes-agent.service" ];
        unitConfig.RequiresMountsFor = [
          guestSecrets
          cfg.stateDir
        ];
        path = [ pkgs.util-linux ];
        enableStrictShellChecks = true;
        serviceConfig = {
          Type = "oneshot";
          RemainAfterExit = true;
          UMask = "0077";
          StateDirectory = "hermes-auth";
        };
        script = ''
          seen=$STATE_DIRECTORY/seeded
          new=$(sha256sum < ${guestSecrets}/auth)
          if [ "$new" != "$(cat "$seen" 2> /dev/null)" ]; then
            setpriv --reuid ${cfg.user} --regid ${cfg.group} --init-groups \
              tee ${cfg.stateDir}/.hermes/auth.json < ${guestSecrets}/auth > /dev/null
            printf '%s\n' "$new" > "$seen"
          fi
        '';
      };
    };
in
{
  flake.modules.nixos.hermes =
    {
      config,
      lib,
      pkgs,
      ...
    }:
    let
      secret = name: config.sops.secrets."hermes-${name}".path;
    in
    {
      imports = [ box.host ];

      microvm.vms.hermes.config = {
        imports = [ guest ];
        time.timeZone = config.time.timeZone;
      };

      sops.secrets = lib.listToAttrs (
        map (
          name:
          lib.nameValuePair "hermes-${name}" {
            key = "hermes/${name}";
            restartUnits = [ "microvm-virtiofsd@hermes.service" ];
          }
        ) secrets
      );

      systemd.services."microvm-virtiofsd@hermes".serviceConfig.ExecStartPre = map (
        name: "${lib.getExe' pkgs.coreutils "install"} -D -m 0400 ${secret name} ${hostSecrets}/${name}"
      ) secrets;
    };
}
