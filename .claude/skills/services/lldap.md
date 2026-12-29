# lldap

[lldap.nix](../../../modules/services/lldap.nix) runs [lldap](https://github.com/lldap/lldap), a small
LDAP directory of people, groups and passwords, at `people.DOMAIN` through the LAN proxy, on the LAN and the
tailnet only ([proxy skill](../proxy/SKILL.md)). People and groups are made in its web page, not in Nix.
[Authelia](identity.md) signs everyone in from it, [Jellyfin](jellyfin.md#sign-in) also checks passwords against it, and
[Seerr](arr.md) through Jellyfin.

LDAP listens on loopback, where a guard admits only those two. The web page has no second factor and lldap does
not slow down guessing, so Authelia admits only `marcos` to it (`forwardAuth`), who then signs in to lldap itself with the same password.
`marcos` is the one member of `lldap_admin`, so everyone else stays out of it. Authelia cannot change that group's passwords: `marcos` changes
theirs on the page, and everyone's email too, by which apps may match an account. With Authelia down the page is closed: repair Authelia over SSH.

When nobody is in `lldap_admin`, lldap makes `admin` at its next start with `lldap/admin-password`, and does not start if a user of that name
exists. So never empty the group while `admin` exists; to recover a lost `marcos` password, delete `admin` if it is there, take `marcos` out of the group in the database,
deploy with `forwardAuth` off, restart lldap and set a new one as `admin`.

The database is `lldap` on the shared PostgreSQL. `/var/lib/private/lldap/server_key`, made at the first
start, is part of every password: a restored dump without it accepts none, so restore both ([backups skill](../backups/SKILL.md)).

## Setup

The passwords must exist before the deploy that adds what reads them:

```sh
f=secrets/hosts/bastion.yaml
openssl rand -hex 24 | jaq -R . | sops set --value-stdin $f '["lldap"]["admin-password"]'
openssl rand -hex 24 | jaq -R . | sops set --value-stdin $f '["jellyfin"]["ldap-password"]'
openssl rand -hex 24 | jaq -R . | sops set --value-stdin $f '["authelia"]["ldap-password"]'
```

An empty database gets `admin` with the first. Authelia needs step 1 to start, so deploy with `forwardAuth` off until
step 5 is done, and sign in as `admin` (`sops -d --extract '["lldap"]["admin-password"]' secrets/hosts/bastion.yaml`):

1. Create the user `jellyfin` with the second password, in `lldap_strict_readonly` and no other group, and the user `authelia`
   with the third, in `lldap_password_manager` and no other group. The two services search with them.
   Without its group, `authelia` sees only itself: lldap logs `Unprivileged search` and everyone is told their password is wrong.
2. Create the groups below, spelled exactly so.
3. Create each person, with their email and display name. Two-factor registrations and app accounts follow the user name, so it never changes.
   Nobody takes the name `nixflix`, the [native Jellyfin account](jellyfin.md#sign-in), which their sign-in would adopt.
4. Have whoever joins `people` register a second factor right away. Until then their password and their mailbox are enough to register one.
5. Put `marcos` in `lldap_admin`, sign in as `marcos`, and delete `admin`.

| Group | Gives |
|---|---|
| `people` | sign-in to the OIDC apps, except those whose client names its people |
| `opencloudUser`, `opencloudAdmin` | OpenCloud, one of the two |
| `jellyfin`, `jellyfin-admins` | Jellyfin, and its admin, for someone also in `people` or in the client's `passwordOnly` ([identity](identity.md)); [Seerr](arr.md) needs an account there too |
| `grafana-admins`, `forgejo-admins` | Grafana and Forgejo, which admit nobody else |
| `mealie-admins`, `sparkyfitness-admins` | admin in Mealie and SparkyFitness |
| `xuxulo`, `keeper` | the Xuxulo table, and its Keeper |

Rotating `jellyfin/ldap-password` or `authelia/ldap-password` also means setting it on that user in the web page, first and then deploying at once: until both match,
Jellyfin and Seerr refuse every lldap password, or nobody signs in through Authelia, which then does not start and keeps the page closed.
If Authelia's was deployed first, deploy the old value again.
