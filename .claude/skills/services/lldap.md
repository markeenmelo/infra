# lldap

[lldap.nix](../../../modules/services/lldap.nix) runs [lldap](https://github.com/lldap/lldap), a small
LDAP directory of people, groups and passwords, at `people.DOMAIN` through the LAN proxy, on the LAN and the
tailnet only ([proxy skill](../proxy/SKILL.md)). People and groups are made in its web page, not in Nix.
[Jellyfin](jellyfin.md#sign-in) checks passwords against it, and [Seerr](arr.md) through Jellyfin.
Authelia does not read it yet: it has its own people and passwords ([identity](identity.md)), so a password changed
in one stays as it was in the other, and someone who leaves, or loses Jellyfin, is removed from both.

LDAP listens on loopback, where a guard admits only Jellyfin. The web page has no second factor and lldap does
not slow down guessing, so `admin` keeps a long random password and everyone else stays out of `lldap_admin`.

The database is `lldap` on the shared PostgreSQL. `/var/lib/private/lldap/server_key`, made at the first
start, is part of every password: a restored dump without it accepts none, so restore both ([backups skill](../backups/SKILL.md)).

## Setup

Both passwords must exist before the deploy that adds the module:

```sh
f=secrets/hosts/bastion.yaml
openssl rand -hex 24 | jaq -R . | sops set --value-stdin $f '["lldap"]["admin-password"]'
openssl rand -hex 24 | jaq -R . | sops set --value-stdin $f '["jellyfin"]["ldap-password"]'
```

After it, sign in at `https://people.DOMAIN` as `admin` with the first, which every start sets again from sops
(`sops -d --extract '["lldap"]["admin-password"]' secrets/hosts/bastion.yaml`):

1. Create the groups `jellyfin` and `jellyfin-admins`.
2. Create the user `jellyfin` with the second password, in `lldap_strict_readonly` and no other group. It is the account
   Jellyfin searches with.
3. Create each person under their Authelia username, and add them to `jellyfin`.

Rotating `jellyfin/ldap-password` also means setting it on the user `jellyfin` in the web page; until both match, Jellyfin and Seerr
refuse every lldap password.
