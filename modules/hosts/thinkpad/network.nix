{
  fleet.hosts.thinkpad.module =
    {
      config,
      lib,
      pkgs,
      ...
    }:
    let
      gpclient = lib.getExe' pkgs.gpclient "gpclient";
    in
    {
      environment.systemPackages = [
        pkgs.gpauth
        pkgs.gpclient
        (lib.hiPrio (
          pkgs.runCommand "gpgui-hidden" { } ''
            mkdir -p "$out/share/applications"
            sed '/^\[Desktop Entry\]$/a NoDisplay=true' \
              ${pkgs.gpclient}/share/applications/gpgui.desktop > "$out/share/applications/gpgui.desktop"
          ''
        ))
        (pkgs.writeShellApplication {
          name = "seneca-vpn";
          runtimeInputs = [ pkgs.procps ];
          text = ''
            restore() {
              echo "seneca-vpn: restoring the exit node, up to 5 minutes while vpn-ca is offline" >&2
              sudo systemctl start --wait tailscale-exit-node || true
              if systemctl is-failed --quiet tailscale-exit-node ||
                ! ${lib.getExe config.services.tailscale.package} status --json | ${lib.getExe pkgs.jaq} -e '.ExitNodeStatus.Online' > /dev/null; then
                echo "seneca-vpn: exit node not restored, see journalctl -u tailscale-exit-node" >&2
                return 1
              fi
            }
            case "''${1:-}" in
              up)
                if pgrep -x 'gpclient|\.gpclient-wrapp' > /dev/null; then
                  echo "seneca-vpn: already connected; run seneca-vpn down first" >&2
                  exit 1
                fi
                sudo systemctl stop tailscale-exit-node
                trap restore EXIT
                trap 'exit 130' INT TERM
                ${lib.getExe config.services.tailscale.package} set --exit-node=
                sudo -E ${gpclient} connect studentvpn.senecacollege.ca --browser --background
                trap - EXIT
                ;;
              down)
                status=0
                sudo ${gpclient} disconnect || status=$?
                restore || status=$?
                exit "$status"
                ;;
              *)
                echo "usage: seneca-vpn up|down" >&2
                exit 2
                ;;
            esac
          '';
        })
      ];
    };
}
