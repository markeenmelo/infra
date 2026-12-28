# lldap

[lldap.nix](../../../modules/services/lldap.nix) runs [lldap](https://github.com/lldap/lldap), a small
LDAP directory of people, groups and passwords, at `people.DOMAIN` through the LAN proxy, on the LAN and the
tailnet only ([proxy skill](../proxy/SKILL.md)). People and groups are made in its web page, not in Nix.
[Authelia](identity.md) signs everyone in from it, [Jellyfin](jellyfin.md#sign-in) also checks passwords against it, and
[Seerr](arr.md) through Jellyfin.

LDAP listens on loopback, where a guard admits only those two. The web page has no second factor and lldap does
not slow down guessing, so `admin` keeps a long random password and everyone else stays out of `lldap_admin`,
whose members Authelia cannot change the password of either.

People can edit their own email there, and apps may match an account by it. lldap refuses an address someone else has.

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

Sign in at `https://people.DOMAIN` as `admin` with the first, which every start sets again from sops
(`sops -d --extract '["lldap"]["admin-password"]' secrets/hosts/bastion.yaml`):

1. Create the user `jellyfin` with the second password, in `lldap_strict_readonly` and no other group, and the user `authelia`
   with the third, in `lldap_password_manager` and no other group. The two services search with them.
   Without its group, `authelia` sees only itself: lldap logs `Unprivileged search` and everyone is told their password is wrong.
2. Create the groups below, spelled exactly so.
3. Create each person, with their email and display name. Two-factor registrations and app accounts follow the user name, so it never changes.
   Nobody takes the name of a [native Jellyfin account](jellyfin.md#sign-in), which their sign-in would adopt.
4. Have whoever joins `people` register a second factor right away. Until then their password alone is enough to register one: it opens
   this page, where the email that receives the code can be changed.

| Group | Gives |
|---|---|
| `people` | sign-in to the OIDC apps, except those whose client names its people |
| `opencloudUser`, `opencloudAdmin` | OpenCloud, one of the two |
| `jellyfin`, `jellyfin-admins` | Jellyfin and Seerr, and Jellyfin's admin |
| `grafana-admins`, `forgejo-admins` | Grafana and Forgejo, which admit nobody else |
| `mealie-admins`, `sparkyfitness-admins` | admin in Mealie and SparkyFitness |
| `xuxulo`, `keeper` | the Xuxulo table, and its Keeper |

Rotating `jellyfin/ldap-password` or `authelia/ldap-password` also means setting it on that user in the web page; until both match,
Jellyfin and Seerr refuse every lldap password, or Authelia does not start.
