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

People sign in through Authelia only; `OIDC_DISABLE_PASSWORD_LOGIN` turns Wallos passwords off. An Authelia sign-in not linked yet takes over the
Wallos account with the same email address, linked already or not; it creates none, so the admin adds a person first. People edit their own address in
[lldap](lldap.md), which only refuses one already in use: keep every Wallos account on the address its owner has there, or someone else can claim it. Wallos sends no PKCE, so its client
sets `pkce = false`, which only a client with a secret may; drop that once upstream sends it. The settings come from the
pool's environment, which overrides the Admin page's. So does `SSRF_ALLOWLIST`, which lets Wallos reach `auth.`
on its private address: the pool ignores the private hosts allowed on that page, while the timers' notifications still use them.

It reads `wallos/oidc-client-secret`, and Authelia its digest `authelia/wallos-client-secret-hash`. To
make or rotate the pair:

```sh
f=secrets/hosts/bastion.yaml
secret=$(openssl rand -hex 32)
printf %s "$secret" | jaq -R . | sops set --value-stdin $f '["wallos"]["oidc-client-secret"]'
nix run nixpkgs#authelia -- crypto hash generate pbkdf2 --password "$secret" | awk '/Digest:/{print $2}' |
  jaq -R . | sops set --value-stdin $f '["authelia"]["wallos-client-secret-hash"]'
unset secret
```

Until
the first account exists, the registration page makes an owner of whoever opens it, from the LAN or
the tailnet; after that it stays closed unless the admin reopens it. After a deploy onto an empty
`/srv/wallos`, register as soon as the unit is active.

## Data

`/srv/wallos`, owned by `wallos`, holds `db` (the SQLite database), `logos` and `tmp`. It
is on the `/srv` backup root ([backups skill](../backups/SKILL.md)).
