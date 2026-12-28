# Miniflux

[miniflux.nix](../../../modules/services/miniflux.nix) runs Miniflux on bastion at `news.DOMAIN`, behind the
LAN proxy only: it is not `public`, so a phone reads it through the Tailscale app.

## Sign-in

People sign in through Authelia only (`DISABLE_LOCAL_AUTH`), to an account that exists and is linked to it: Authelia creates none.
A phone app takes an API key made under Settings → API Keys, or the Google
Reader password set under Settings → Integrations.

Miniflux looks up Authelia once, when it starts, and does not retry. The unit starts after
Authelia and Caddy, but if `auth.DOMAIN` still did not answer, nobody can sign in until `sudo systemctl restart miniflux` on bastion.

An empty database holds no account and no API key: restore the dump. Without one, put any text in `miniflux/api-key`, deploy once with
`OAUTH2_USER_CREATION` on (`miniflux-feeds` fails), sign in, make the key, store it in sops and deploy with the setting off. That account is not an administrator.

## Feeds

`feeds` in the module is the list `miniflux-feeds` imports into the account that made `miniflux/api-key` at each start
of Miniflux and each change of the list. The import skips feeds already subscribed, so it only
adds: a feed dropped from the list stays until it is deleted in the app, and feeds added in the app
are kept. A declared feed deleted only in the app comes back at the next start, so dropping one for
good means removing it from `feeds` too.

## Secrets

`miniflux/api-key`, `miniflux/oidc-client-secret` and its digest
`authelia/miniflux-client-secret-hash` in `secrets/hosts/bastion.yaml`. All three must exist before
the deploy that adds the module, or sops-nix fails the activation. The key is made in the app, as `marcos`, and is that
account's full access: only the import reads it.

```sh
f=secrets/hosts/bastion.yaml
read -rs t && printf %s "$t" | jaq -R . | sops set --value-stdin $f '["miniflux"]["api-key"]'; unset t
secret=$(openssl rand -hex 32)
printf %s "$secret" | jaq -R . | sops set --value-stdin $f '["miniflux"]["oidc-client-secret"]'
nix run nixpkgs#authelia -- crypto hash generate pbkdf2 --password "$secret" | awk '/Digest:/{print $2}' |
  jaq -R . | sops set --value-stdin $f '["authelia"]["miniflux-client-secret-hash"]'
unset secret
```

Read and starred state is in the `miniflux` database of the shared PostgreSQL, which the nightly
dumps cover ([backups skill](../backups/SKILL.md)).
