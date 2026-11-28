{ config, lib, ... }:
let
  port = config.fleet.garagePort;
  bucket = "nix-cache";
  key = "circus";
  quota = "250GB";
in
{
  options.fleet.garagePort = lib.mkOption {
    type = lib.types.port;
    description = "Port on bastion's tailnet address where Garage serves its S3 API: the binary cache Circus will upload build outputs to and every host download them from.";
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
        "admin-token"
        "circus-key-id"
        "circus-key-secret"
      ];
      credentials = names: map (name: "${name}:${config.sops.secrets."garage/${name}".path}") names;
      environment = [
        "GARAGE_RPC_SECRET_FILE=%d/rpc-secret"
        "GARAGE_ADMIN_TOKEN_FILE=%d/admin-token"
      ];
      garage = "${lib.getExe cfg.package} -c /etc/garage.toml";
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
            (if lib.hasPrefix "circus-key" name then "garage-bucket.service" else "garage.service")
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
          admin.api_bind_addr = "127.0.0.1:3903";
        };
      };
      systemd.services = {
        garage = {
          unitConfig.RequiresMountsFor = [
            cfg.settings.data_dir
            cfg.settings.metadata_dir
          ];
          serviceConfig = {
            DynamicUser = lib.mkForce false;
            User = "garage";
            Group = "garage";
            LoadCredential = credentials [
              "rpc-secret"
              "admin-token"
            ];
            ExecStartPre = "+${lib.getExe' pkgs.coreutils "chown"} garage:garage ${cfg.settings.data_dir} ${cfg.settings.metadata_dir}";
            Environment = environment;
          };
        };
        garage-bucket = {
          description = "Lay out Garage's one node and create the Nix cache bucket and Circus's key";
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
            api() {
              ${lib.getExe pkgs.curl} -fsS -H @<(printf 'Authorization: Bearer %s\n' "$(< "$CREDENTIALS_DIRECTORY/admin-token")") "$@"
            }
            for _ in $(seq 30); do api http://127.0.0.1:3903/v2/GetClusterHealth > /dev/null 2>&1 && break; sleep 1; done
            layout=$(api http://127.0.0.1:3903/v2/GetClusterLayout)
            if ${lib.getExe pkgs.jaq} -e '.roles | length == 0' <<< "$layout" > /dev/null; then
              ${garage} layout assign -z ${config.networking.hostName} -c 1T "$(${garage} node id -q | cut -d @ -f 1)"
              ${garage} layout apply --version "$(($(${lib.getExe pkgs.jaq} .version <<< "$layout") + 1))"
            fi
            want_id=$(< "$CREDENTIALS_DIRECTORY/circus-key-id")
            want_secret=$(< "$CREDENTIALS_DIRECTORY/circus-key-secret")
            stored=$(api "http://127.0.0.1:3903/v2/GetKeyInfo?search=${key}&showSecretKey=true" 2> /dev/null) || stored={}
            have_id=$(${lib.getExe pkgs.jaq} -r '.accessKeyId // ""' <<< "$stored")
            have_secret=$(${lib.getExe pkgs.jaq} -r '.secretAccessKey // ""' <<< "$stored")
            if [ "$have_id" != "$want_id" ] || [ "$have_secret" != "$want_secret" ]; then
              [ -z "$have_id" ] || api -o /dev/null -X POST "http://127.0.0.1:3903/v2/DeleteKey?id=$have_id"
              key_id=$want_id key_secret=$want_secret \
                ${lib.getExe pkgs.jaq} -n '{ accessKeyId: env.key_id, secretAccessKey: env.key_secret, name: "${key}" }' |
                api -o /dev/null -H 'Content-Type: application/json' --data-binary @- http://127.0.0.1:3903/v2/ImportKey
            fi
            ${garage} bucket info ${bucket} > /dev/null 2>&1 || ${garage} bucket create ${bucket}
            ${garage} bucket allow --read --write --owner ${bucket} --key ${key}
            ${garage} bucket set-quotas --max-size ${quota} ${bucket}
          '';
        };
      };
      networking.firewall.extraInputRules = ''
        iifname "${config.services.tailscale.interfaceName}" tcp dport ${toString port} accept
      '';
    };
}
