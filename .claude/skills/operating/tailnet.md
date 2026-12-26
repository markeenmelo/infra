# Tailnet

[tailscale.nix](../../../modules/operating/tailscale.nix) joins every NixOS host with the auth key in
`secrets/hosts/HOST.yaml` (`tailscale-auth-key`, [secrets.md](secrets.md)) and
keeps `/var/lib/tailscale` under `/persist`, so a host authenticates once and survives reboots
and deploys. SSH is admitted only on the tailnet interface ([ssh.nix](../../../modules/operating/ssh.nix)).

## Auth key

The [OpenTofu project](../opentofu/SKILL.md) mints one pre-authorized, tagged, single-use key per
host and recreates it on apply once expired. The operator moves it into the host file, never
through a terminal that echoes it:

```sh
nix run .#tofu -- tailscale output -json enrollment_keys | jaq .HOST |
  sops set --value-stdin secrets/hosts/HOST.yaml '["tailscale-auth-key"]'
```

The key is read only while `/var/lib/tailscale` holds no login, so it matters only at enrollment
and install ([deploy.md](deploy.md#install)): an expired key in Git blocks nothing until then. A
reinstall whose carried state is rejected joins as a new node under the same name; remove the old
one in the admin console. Never `tailscale logout` a live host.

## VPN exit nodes

[vpn-exit.nix](../../../modules/operating/vpn-exit.nix) runs one more `tailscaled` per country on
bastion, each inside its own Private Internet Access namespace (the PIA account and per-start
keys as for the arr apps, [services: arr](../services/arr.md)), advertised as the exit node
`vpn-COUNTRY` (`vpn-ca`, `vpn-us`, `vpn-br`; regions in `countries`) and tagged `tag:vpn-exit`; the tailnet policy approves them by tag
and admits the admin clients and members to the internet through them. Each joins once with its
own key, `vpn-exit/COUNTRY-auth-key`,
moved like a host's from the `enrollment_keys` output, and keeps `/var/lib/tailscale-COUNTRY`
under `/persist`. Each node's direct peer traffic, the marked UDP from its own tailscaled port, goes around PIA:
`pvCOUNTRY-bypass` routes it over the namespace's bridge and bastion masquerades it, so clients
reach the nodes directly and see bastion's public address as their endpoint; the `vpn-exit`
nftables table lets it reach public addresses only, never the LAN, the tailnet or another
namespace. Control, DERP and the DNS tailscaled forwards for exit clients stay in the tunnel. [vpn-watch.nix](../../../modules/services/vpn-watch.nix) restarts a tunnel that fails or
whose handshake is older than five minutes, and starts its exit node again each time it comes up. Choosing
an exit node is done on the client: the desktops go back to `vpn-ca` at boot, after a re-login and on a deploy that restarts `tailscaled-set` (`tailscale-exit-node` in [desktop.nix](../../../modules/desktop/desktop.nix)), the bar's tailnet panel overrides it until then, except within the 5 minutes the unit keeps polling for an offline `vpn-ca`, when its return replaces a choice made in the bar meanwhile; behind a captive portal the login page needs the exit node cleared in the bar first, an accepted cost of the default; with `vpn-ca` offline it logs so and leaves the exit node as it was, so a deploy does not fail on bastion's state, and only a local fault still there after 5 minutes shows in `systemctl --failed`: a `tailscaled` not `Running` (down, stopped or logged out) or a `tailscale set` that keeps failing, named in its journal line; with `vpn-ca` already the exit node, as it usually is since Tailscale keeps it across restarts, bastion or the tunnel down still leaves them no internet until it returns or another exit node is picked. Their local subnet stays off the tunnel
(`--exit-node-allow-lan-access`, [desktop.nix](../../../modules/desktop/desktop.nix)), since an exit node
never reaches a LAN; on an untrusted network that subnet sees the laptop's local traffic. On the Linux laptops `marcos`
is the Tailscale operator ([noctalia.nix](../../../modules/desktop/noctalia.nix)), an accepted risk: every
process of `marcos`, the Noctalia plugins included, holds the whole LocalAPI (`up`, `down`, `set`,
`serve`, `logout`) without a password, so a bump of those plugins needs their code read, not just
the hash. Every host's auto-connect `tailscale up` carries `--reset`
([desktop.nix](../../../modules/desktop/desktop.nix), [server.nix](../../../modules/operating/server.nix)), since `up` refuses stored non-default settings it is
not given again; `tailscaled-set` re-applies the declared ones after it, on every run of the auto-connect unit
([tailscale.nix](../../../modules/operating/tailscale.nix)), since upstream starts it only with `tailscaled`.
