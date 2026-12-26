# Wallos

[wallos.nix](../../../modules/services/wallos.nix) runs [Wallos](https://github.com/ellite/Wallos), a
subscription and recurring-payment tracker, at `wallos.DOMAIN` through the LAN proxy, on the LAN
and the tailnet only ([proxy skill](../proxy/SKILL.md)).

It is built from source and served by PHP-FPM behind a Caddy site on loopback, like
[oPodSync](opodsync.md), because nixpkgs neither packages nor configures it. The source is a tack pin on its release tags.
[pkgs/wallos.nix](../../../pkgs/wallos.nix) links the three paths it writes in its web root (`db`,
`logos` and `.tmp`, where a restore unpacks) to `/srv/wallos`, so the code itself stays read-only in the store. It
runs on the PHP version of upstream's Dockerfile: upstream's own test suite (`php tests/run.php`) fails on
newer ones, so read the Dockerfile's `FROM` when a release moves it.

`wallos-migrate` creates or migrates the database before PHP-FPM or any job starts. Upstream's cron table is a
timer per job; compare it with the release's `cronjobs` file when the pin moves, since a new job there runs nowhere
until it is added. The update check is left out, as the pin moves by itself. The units drop the jobs'
output, which names users, and keep PHP's errors.

The Caddy site refuses what upstream's `nginx.default.conf` does (the database, `.tmp`, `includes` and any PHP
uploaded as a logo), and `migrations` too; keep it in step with that file. Caddy reads the logos itself, so
`phpfpm-wallos` forces `UMask` back to `0022` from the module's `0007`, and `/srv/wallos` lets Caddy's group through to
`logos` while `db` admits only `wallos`.

## Sign-in

Wallos keeps its own accounts, not Authelia's. Its web sign-in sends no PKCE, and every client in
[authelia.nix](../../../modules/services/authelia.nix) must require S256, so its OIDC is not enabled. Until
the first account exists, the registration page makes an owner of whoever opens it, from the LAN or
the tailnet; after that it stays closed unless the admin reopens it. After a deploy onto an empty
`/srv/wallos`, register as soon as the unit is active.

## Data

`/srv/wallos`, owned by `wallos`, holds `db` (the SQLite database), `logos` and `tmp`. It
is on the `/srv` backup root ([backups skill](../backups/SKILL.md)).
