# Identity

[authelia.nix](../../../modules/services/authelia.nix) runs the portal every app's single sign-on
redirects to. Both of bastion's proxies forward `auth.` to its port on loopback
([proxy skill](../proxy/SKILL.md)), and the firewall opens that port on no interface. The
session cookie is set on the whole domain, so an app behind Caddy `forward_auth` sees the
session; the proxies strip it before any app but the portal ([proxy skill](../proxy/SKILL.md)).
A session lasts twelve hours, idle or not: a Xuxulo table that talks only over its websocket sends
Authelia nothing after the upgrade, so any shorter idle limit would meet its next reconnect with a
sign-in redirect the websocket cannot follow, as Authelia's defaults (five minutes, an hour) did.

Authelia is also the OIDC provider. An app module declares its client in `fleet.oidc.clients.ID`
(Authelia's client schema); every client gets the `people` policy (two factors, only the lldap
group `people`), or with `people` set a `people-ID` policy admitting only those user names, and `passwordOnly` adds people who need no second factor, S256 PKCE
(unless a confidential app that cannot send it sets `pkce = false`) and `openid profile email`, and a confidential one reads its pbkdf2
digest from `authelia/ID-client-secret-hash` while the app holds the plaintext under its own
key. The tokens are signed with `authelia/oidc-signing-key` and `authelia/oidc-hmac`; replacing
either signs every app out. The `authelia-HOST` check fails a client that drops the policy, or
PKCE without `pkce = false`, which the module refuses to one without a secret, or redirects anywhere but https, a native app's loopback (`http://127.0.0.1`,
`http://localhost`) or an app's own scheme. A client that must
stay signed in while its machine sleeps sets `lifespan = "sync"`, the module's long refresh token;
every other client keeps Authelia's default lifespans. A person's lldap groups become the `groups`
claim, which is how apps such as OpenCloud and Jellyfin assign roles.

People, their groups and their passwords live in [lldap](lldap.md), which Authelia
rereads every few minutes. A person changes their own password in the portal's settings, after a second factor or, for someone who has
none, a code sent by mail; the module refuses weak ones. There is no reset of a forgotten password, since a mailbox would then be enough to take over
an account that signs in with a password alone (the Xuxulo players): an admin sets a new one in lldap, whose own admins change theirs there too.
Without lldap, or with a wrong `authelia/ldap-password`, Authelia does not start and nobody signs in.

Two-factor registrations (kept by user name), sessions and bans are in the `authelia-main` database of the shared
[PostgreSQL](../../../modules/services/postgresql.nix), encrypted with `authelia/storage`; losing that
key loses every registration. PostgreSQL 17 keeps its data on `apps/postgresql` and refuses
to start without `PG_VERSION` there, so a missing pool never initializes an empty cluster. A
major version bump is a dump and restore, never a package change alone. The module sets the
package with `mkForce`, because upstream's SparkyFitness module sets its own when it provisions
its database. Mail (identity checks for new devices) goes out through the disroot account with
`authelia/smtp-password`. Authelia does not test that account when it starts: the test is fatal,
so a mail server that refuses a connection for a minute would fail a deploy and keep sign-in down
after a reboot. A wrong password or address shows only when a mail is sent. The `authelia-HOST`
check runs `validate-config` on the generated configuration with dummy secrets.
