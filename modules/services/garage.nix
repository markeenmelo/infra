{ config, lib, ... }:
let
  port = config.fleet.garagePort;
  bucket = "nix-cache";
  key = "niks3";
  quota = "180GB";
in
{
  options.fleet.garagePort = lib.mkOption {
    type = lib.types.port;
    description = "Port on bastion's tailnet address where Garage serves its S3 API: the binary cache the builder uploads build outputs to through niks3 and every host downloads them from.";
  };
  config.fleet.garagePort = 3900;

  config.flake.modules.nixos.garage =
    {
      config,
      lib,
      pkgs,
      ...
    }:
    let
      cfg = config.services.garage;
      secrets = [
        "rpc-secret"
        "niks3-key-id"
        "niks3-key-secret"
      ];
      credentials = names: map (name: "${name}:${config.sops.secrets."garage/${name}".path}") names;
      environment = [
        "GARAGE_RPC_SECRET_FILE=%d/rpc-secret"
        "GARAGE_ALLOW_WORLD_READABLE_SECRETS=true"
      ];
      garage = "${lib.getExe cfg.package} -c /etc/garage.toml";
      jaq = lib.getExe pkgs.jaq;
    in
    {
      users = {
        users.garage = {
          isSystemUser = true;
          group = "garage";
          uid = 361;
        };
        groups.garage.gid = 361;
      };
      sops.secrets = lib.listToAttrs (
        map (name: {
          name = "garage/${name}";
          value.restartUnits = [
            (if lib.hasPrefix "niks3-key" name then "garage-bucket.service" else "garage.service")
          ];
        }) secrets
      );
      services.garage = {
        enable = true;
        package = pkgs.garage_2;
        settings = {
          replication_factor = 1;
          db_engine = "lmdb";
          data_dir = "/var/cache/garage/data";
          metadata_dir = "/var/cache/garage/meta";
          rpc_bind_addr = "127.0.0.1:3901";
          rpc_public_addr = "127.0.0.1:3901";
          s3_api = {
            s3_region = "garage";
            api_bind_addr = "[::]:${toString port}";
          };
        };
      };
      systemd.services = {
        garage = {
          unitConfig.RequiresMountsFor = [
            cfg.settings.data_dir
            cfg.settings.metadata_dir
          ];
          serviceConfig = {
            DynamicUser = false;
            Restart = "on-failure";
            RestartSec = 5;
            User = "garage";
            Group = "garage";
            LoadCredential = credentials [
              "rpc-secret"
            ];
            ExecStartPre = "+${lib.getExe' pkgs.coreutils "chown"} garage:garage ${cfg.settings.data_dir} ${cfg.settings.metadata_dir}";
            Environment = environment;
          };
        };
        garage-bucket = {
          description = "Lay out Garage's one node and create the Nix cache bucket and its key";
          after = [ "garage.service" ];
          requires = [ "garage.service" ];
          wantedBy = [ "garage.service" ];
          serviceConfig = {
            Type = "oneshot";
            RemainAfterExit = true;
            User = "garage";
            Group = "garage";
            LoadCredential = credentials secrets;
            Environment = environment;
          };
          enableStrictShellChecks = true;
          script = ''
            api() { ${garage} json-api "$@"; }
            for _ in $(seq 30); do api GetClusterHealth > /dev/null 2>&1 && break; sleep 1; done
            layout=$(api GetClusterLayout)
            if ${jaq} -e '.roles | length == 0' <<< "$layout" > /dev/null; then
              ${garage} layout assign -z ${config.networking.hostName} -c 1T "$(${garage} node id -q | cut -d @ -f 1)"
              ${garage} layout apply --version "$(($(${jaq} .version <<< "$layout") + 1))"
            fi
            want_id=$(< "$CREDENTIALS_DIRECTORY/niks3-key-id")
            want_secret=$(< "$CREDENTIALS_DIRECTORY/niks3-key-secret")
            keys=$(api ListKeys)
            if want=$want_id ${jaq} -e 'any(.[]; .id == env.want)' <<< "$keys" > /dev/null; then
              stored=$(want=$want_id ${jaq} -n '{ id: env.want, showSecretKey: true }' | api GetKeyInfo -)
              if [ "$(${jaq} -r .secretAccessKey <<< "$stored")" != "$want_secret" ]; then
                echo "garage-bucket: Garage cannot change a key's secret; rotate niks3-key-id together with niks3-key-secret" >&2
                exit 1
              fi
            else
              key_id=$want_id key_secret=$want_secret \
                ${jaq} -n '{ accessKeyId: env.key_id, secretAccessKey: env.key_secret, name: "${key}" }' |
                api ImportKey - > /dev/null
            fi
            ${garage} bucket info ${bucket} > /dev/null 2>&1 || ${garage} bucket create ${bucket}
            ${garage} bucket allow --read --write --owner ${bucket} --key "$want_id"
            ${garage} bucket set-quotas --max-size ${quota} ${bucket}
            for old in $(want=$want_id ${jaq} -r '.[] | select(.id != env.want) | .id' <<< "$keys"); do
              old=$old ${jaq} -n '{ id: env.old }' | api DeleteKey - > /dev/null
            done
          '';
        };
      };
      networking.firewall.extraInputRules = ''
        iifname "${config.services.tailscale.interfaceName}" tcp dport ${toString port} accept
      '';
    };
}
