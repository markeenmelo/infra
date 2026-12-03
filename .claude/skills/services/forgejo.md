# Forgejo

[forgejo.nix](../../../modules/forgejo.nix) runs Forgejo, the fleet's Git forge, at `git.DOMAIN`.
The LAN proxy serves the web UI and HTTPS Git; it is not published. Git over SSH is Forgejo's
own SSH server on port 2222, opened on the tailnet interface only, as user `git`
(`ssh://git@git.DOMAIN:2222/OWNER/REPO.git`); the system sshd and its `AllowUsers` stay
untouched.

## Data

The repositories live in `/srv/forgejo/repositories` on `tank/forgejo`, so a clone or push wakes
`tank`'s disks and sanoid takes no hourly snapshot there. Everything else Forgejo writes (the SSH
host key, attachments, indexes, and the generated `SECRET_KEY`, `INTERNAL_TOKEN` and JWT secrets)
lives in `/srv/forgejo` on `apps/forgejo`, snapshotted hourly. Both datasets are backup roots, and
`forgejo` and `forgejo-secrets` require both mounts, so a pool that fails to import keeps Forgejo
down instead of writing to the directory beneath. The boot-time tmpfiles pass runs after
`local-fs.target`, which a `nofail` mount is not ordered before, so `forgejo-layout`, a oneshot
without a sandbox, reapplies the module's tmpfiles rules under `/srv/forgejo` once both are
mounted and before `forgejo-secrets`. That lays out and owns a freshly created dataset, which
`forgejo-secrets` needs: its sandbox binds `/srv/forgejo/custom` and fails to start when that is
missing. The `forgejo` uid and gid are pinned. The database is `forgejo` in the
shared PostgreSQL, over the socket with peer authentication, and the nightly dump takes it.
Losing `/srv/forgejo/custom/conf` breaks two-factor secrets and tokens stored encrypted with
`SECRET_KEY`; restore it with the repositories.

The module runs nixpkgs' `forgejo`, the newest stable release, rather than `forgejo-lts`, for
the Actions features CI uses (job summaries, server-side `if`, the rerun and job APIs); a stable
release is supported for about three months, so `nix run .#update` moves it to the next one. Each
such move runs the database migrations on start. Forgejo cannot migrate down, so a rollback past
one needs the snapshot and the dump from before it.

## Sign-in

Only Authelia: local password sign-in is off, and the first OIDC sign-in registers the account.
The `authelia` authentication source is not in `app.ini`; the unit's `preStart` adds it on the
first start and updates it on every later one, so its settings live in the module. It admits only
people whose `groups` claim holds `forgejo-admins` and makes them site admins; the module gives
that group to `marcos`. Git over HTTPS and API clients (`tea`, GitNex) use access tokens created
in the user settings, since an OIDC account has no password.

## Secrets

`forgejo/oidc-client-secret` and its digest `authelia/forgejo-client-secret-hash` in
`secrets/hosts/bastion.yaml`. Both must exist before the deploy that adds the module, or
sops-nix fails the activation.

```sh
f=secrets/hosts/bastion.yaml
secret=$(openssl rand -hex 32)
printf %s "$secret" | jaq -R . | sops set --value-stdin $f '["forgejo"]["oidc-client-secret"]'
nix run nixpkgs#authelia -- crypto hash generate pbkdf2 --password "$secret" | awk '/Digest:/{print $2}' |
  jaq -R . | sops set --value-stdin $f '["authelia"]["forgejo-client-secret-hash"]'
unset secret
```
