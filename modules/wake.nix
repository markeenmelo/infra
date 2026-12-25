{ config, ... }:
{
  perSystem =
    { lib, pkgs, ... }:
    let
      oracle-boot = pkgs.writeShellApplication {
        name = "oracle-boot";
        excludeShellChecks = [ "SC2016" ];
        runtimeInputs = [
          pkgs.bash
          pkgs.coreutils
          # shortcut: oci-cli 3.99.1 caps python-dateutil below nixpkgs' 4.0.0; drop once nixpkgs' oci-cli builds
          (pkgs.oci-cli.overridePythonAttrs (old: {
            pythonRelaxDeps = old.pythonRelaxDeps ++ [ "python-dateutil" ];
          }))
        ];
        text = ''
          export OCI_CLI_USER=''${TF_VAR_user_ocid:?} OCI_CLI_TENANCY=''${TF_VAR_tenancy_ocid:?} OCI_CLI_FINGERPRINT=''${TF_VAR_fingerprint:?}
          export OCI_CLI_KEY_CONTENT=''${TF_VAR_private_key:?} OCI_CLI_REGION=''${TF_VAR_region:?}
          name=$1 public=$2 tailnet=$3 unlock=$4
          open() { timeout 5 bash -c ': > "/dev/tcp/$1/$2"' _ "$@" 2> /dev/null; }
          instance() {
            oci compute instance list --compartment-id "$OCI_CLI_TENANCY" --display-name "$name" \
              --lifecycle-state "$1" --query 'data[0].id' --raw-output
          }
          action=START
          id=$(instance STOPPED)
          if [ -z "$id" ]; then
            if open "$public" "$unlock"; then
              echo "wake: $name waits for its passphrase, run unlock" >&2
              exit 1
            fi
            if open "$public" 443 || open "$tailnet" 22; then
              echo "wake: $name answers, so it is up" >&2
              exit 1
            fi
            action=RESET
            id=$(instance RUNNING)
          fi
          if [ -z "$id" ]; then
            for state in STARTING STOPPING; do
              found=$(instance "$state")
              [ -z "$found" ] || { echo "wake: $name is ''${state,,}, try again in a minute" >&2; exit 1; }
            done
            echo "wake: Oracle has no stopped or running instance named $name" >&2
            exit 1
          fi
          if [ "$action" = RESET ]; then
            read -r -p "wake: Oracle calls $name running, but it answers nowhere from this machine. Reset it? [y/N] " answer < /dev/tty
            [ "$answer" = y ] || exit 1
          fi
          oci compute instance action --instance-id "$id" --action "$action" > /dev/null
        '';
      };
    in
    {
      apps.wake = {
        meta.description = "wake edge: power on the edge instance through the Oracle Cloud API; bastion and beast wake from the UniFi console";
        program = pkgs.writeShellApplication {
          name = "wake";
          runtimeInputs = [
            pkgs.git
            pkgs.sops
          ];
          text = ''
            cd "$(git rev-parse --show-toplevel)"
            case ''${1-} in
              edge) sops exec-env secrets/oracle/operator.yaml "${lib.getExe oracle-boot} edge ${config.fleet.hosts.edge.publicAddress} ${config.fleet.hosts.edge.tailnetAddress} ${toString config.fleet.hosts.edge.unlock.port}" ;;
              *) echo "wake: only edge wakes here, not ''${1-}; bastion and beast wake from the UniFi console (unifi.ui.com)" >&2; exit 1 ;;
            esac
          '';
        };
      };
    };
}
