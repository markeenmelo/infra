# Miniflux

[miniflux.nix](../../../modules/services/miniflux.nix) runs Miniflux on bastion at `news.DOMAIN`, behind the
LAN proxy only: it is not `public`, so a phone reads it through the Tailscale app.

## Sign-in

People sign in through Authelia only (`DISABLE_LOCAL_AUTH`), to an account that exists and is linked to it: Authelia creates none.
A phone app takes an API key made under Settings → API Keys, or the Google
Reader password set under Settings → Integrations.

Miniflux looks up Authelia once, when it starts, and does not retry. The unit starts after
Authelia and Caddy, but if `auth.DOMAIN` still did not answer, nobody can sign in until `sudo systemctl restart miniflux` on bastion.

An empty database holds no account and no feeds: restore the dump. Without one, deploy once with
`OAUTH2_USER_CREATION` on, sign in, and deploy with the setting off. That account is not an administrator.

## Feeds

Feeds are added and removed in the apps, never in Nix: the database is their only record. In Zen,
RSSHub Radar ([zen.nix](../../../modules/desktop/zen.nix)) finds the feeds of the open page and hands
one to Miniflux's own add page, so it holds no key. Set it up by hand in each profile: in its settings,
turn on Miniflux under the quick subscriptions with `https://news.DOMAIN`.

## Secrets

`miniflux/oidc-client-secret` and its digest
`authelia/miniflux-client-secret-hash` in `secrets/hosts/bastion.yaml`. Both must exist before
the deploy that adds the module, or sops-nix fails the activation.

```sh
f=secrets/hosts/bastion.yaml
secret=$(openssl rand -hex 32)
printf %s "$secret" | jaq -R . | sops set --value-stdin $f '["miniflux"]["oidc-client-secret"]'
nix run nixpkgs#authelia -- crypto hash generate pbkdf2 --password "$secret" | awk '/Digest:/{print $2}' |
  jaq -R . | sops set --value-stdin $f '["authelia"]["miniflux-client-secret-hash"]'
unset secret
```

Feeds, read and starred state are in the `miniflux` database of the shared PostgreSQL, which the nightly
dumps cover ([backups skill](../backups/SKILL.md)).
