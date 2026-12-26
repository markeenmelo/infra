# Actual

[actual.nix](../../../modules/services/actual.nix) runs nixpkgs' Actual server, the envelope budget, at
`budget.DOMAIN` through the LAN proxy, on the LAN and the tailnet only
([proxy skill](../proxy/SKILL.md)).

## Sign-in

Only Authelia signs in: `allowedLoginMethods` refuses password and header logins. Every start
re-reads the OpenID settings and discovers Authelia. The first person to sign in becomes the
owner, so the client's `people` admits only the operator; someone else needs a name added there
and the owner adding them in Actual's user directory (`userCreationMode` stays `manual`). A first start whose discovery fails would leave Actual with no
login method, and its unauthenticated bootstrap route would then let any visitor set a password,
so both proxies block that route (`blocked` in the module), and the unit fetches the discovery
document before Actual starts, so a start while Authelia is down fails and retries instead of
leaving Actual without a sign-in. It is a
confidential client: Actual reads `actual/oidc-client-secret` through `LoadCredential` into the
config the upstream module renders in `/run/actual`, and Authelia its digest
`authelia/actual-client-secret-hash`.

## Data

Budgets and the server's users and sessions are SQLite files in `/var/lib/private/actual`, its
`DynamicUser` state directory, kept under `/persist` and so in the backups' snapshot.
