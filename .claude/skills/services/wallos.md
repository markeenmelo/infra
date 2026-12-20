# Wallos

[wallos.nix](../../../modules/wallos.nix) runs [Wallos](https://github.com/ellite/Wallos), a
subscription and recurring-payment tracker, at `wallos.DOMAIN` through the LAN proxy, on the LAN
and the tailnet only ([proxy skill](../proxy/SKILL.md)).

It is a container, like [MinusPod](minuspod.md), because nixpkgs neither packages nor configures
it. The image is the newest `X.Y.Z` release's linux/amd64 manifest fetched by digest into the
store (`dockerTools.pullImage`); `nix run .#update` moves the pin and its hash. The image runs
nginx, PHP-FPM and cron as root with `no-new-privileges`, and its startup script maps its
`www-data` to `PUID`/`PGID`, the pinned `wallos` user, before chowning its web root.

## Network

It sits on podman's default bridge with port 80 published on `127.0.0.1:8283`, not on the host
network like MinusPod: its nginx listens on `[::]:80` and PHP-FPM on `127.0.0.1:9000`, both fixed
in the image, and the host network would bind the first on every bastion address and put an
unauthenticated FastCGI port beside Mealie's 9000. Two loopback guards admit only Caddy and
root: one on `127.0.0.1:8283`, and one on `podman0` port 80, since a local process can also reach
the container at its bridge address. Caddy passes only the first: the guards run in the output
hook before netavark rewrites its connection to the bridge. bastion routes for the tailnet, so the
`podman-forward` nftables table drops every new connection routed into `podman0`; bastion's own
connections leave through the output hook and never meet it.

## Sign-in

Wallos keeps its own accounts, not Authelia's. Its web sign-in sends no PKCE, and every client in
[authelia.nix](../../../modules/authelia.nix) must require S256, so its OIDC is not enabled. Until
the first account exists, the registration page makes an owner of whoever opens it, from the LAN or
the tailnet; after that it stays closed unless the admin reopens it. After a deploy onto an empty
`/srv/wallos`, register as soon as the unit is active.

## Data

`/srv/wallos`, owned by `wallos` with mode 0700, holds `db` (the SQLite database) and `logos`. It
is on the `/srv` backup root ([backups skill](../backups/SKILL.md)).
