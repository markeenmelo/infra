# Miniflux

[miniflux.nix](../../../modules/services/miniflux.nix) runs Miniflux on bastion at `news.DOMAIN`, behind the
LAN proxy only: it is not `public`, so a phone reads it through the Tailscale app.

## Sign-in

The module creates one local admin, `marcos`, whose password is `miniflux/admin-password`. Authelia
sign-in is offered but creates no users: sign in with the password once, then link the Authelia
account under Settings. Local sign-in stays on, because the feed import and the phone apps
authenticate with it: a phone app takes an API key made under Settings → API Keys, or the Google
Reader password set under Settings → Integrations.

Miniflux looks up Authelia once, when it starts, and does not retry. The unit starts after
Authelia and Caddy, but if `auth.DOMAIN` still did not answer, the Authelia button stays broken
while local sign-in works, until `sudo systemctl restart miniflux` on bastion.

`CREATE_ADMIN` only creates a missing user, so changing `miniflux/admin-password` does not change the
password Miniflux holds, and the import then fails until
`sudo -u postgres env DATABASE_URL='host=/run/postgresql dbname=miniflux' miniflux -reset-password` on bastion
sets the same value.

## Feeds

`feeds` in the module is the list `miniflux-feeds` imports into the admin's account at each start
of Miniflux and each change of the list. The import skips feeds already subscribed, so it only
adds: a feed dropped from the list stays until it is deleted in the app, and feeds added in the app
are kept. A declared feed deleted only in the app comes back at the next start, so dropping one for
good means removing it from `feeds` too.

## Secrets

`miniflux/admin-password`, `miniflux/oidc-client-secret` and its digest
`authelia/miniflux-client-secret-hash` in `secrets/hosts/bastion.yaml`. All three must exist before
the deploy that adds the module, or sops-nix fails the activation. The password goes into a netrc
file, so it must have no spaces.

```sh
f=secrets/hosts/bastion.yaml
openssl rand -hex 32 | jaq -R . | sops set --value-stdin $f '["miniflux"]["admin-password"]'
secret=$(openssl rand -hex 32)
printf %s "$secret" | jaq -R . | sops set --value-stdin $f '["miniflux"]["oidc-client-secret"]'
nix run nixpkgs#authelia -- crypto hash generate pbkdf2 --password "$secret" | awk '/Digest:/{print $2}' |
  jaq -R . | sops set --value-stdin $f '["authelia"]["miniflux-client-secret-hash"]'
unset secret
```

Read the admin password for the first sign-in with `sops -d --extract '["miniflux"]["admin-password"]' $f`.

Read and starred state is in the `miniflux` database of the shared PostgreSQL, which the nightly
dumps cover ([backups skill](../backups/SKILL.md)).
