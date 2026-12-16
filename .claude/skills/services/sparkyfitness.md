# SparkyFitness

[sparkyfitness.nix](../../../modules/sparkyfitness.nix) runs
[SparkyFitness](https://github.com/CodeWithCJ/SparkyFitness), the food, weight and exercise
tracker, at `fitness.DOMAIN` through the LAN proxy, on the LAN and the tailnet only
([proxy skill](../proxy/SKILL.md)), so its phone app syncs through Tailscale. Its license is
source-available and non-commercial.

It runs upstream's own NixOS module (`nix/module.nix`) from the `sparkyfitness` pin, which
follows release tags, with the server and frontend built from that pin's expressions against
bastion's nixpkgs: upstream publishes no binary cache. Their check phases (typecheck, lint and
the server's test suite) are off: they test upstream's code, not this build, and the suite is
slow and timing-sensitive on bastion. Upstream calls the Nix files a community contribution
it does not test, so a release can break them; its own workflow refreshes their pnpm hashes on
`main`. The module's nginx is off: a loopback Caddy site serves the static frontend and passes
`/api`, `/uploads`, `/health-data` and `/mcp` to the backend, as upstream's nginx does, and
the LAN proxy forwards to that site.

## Sign-in

Only Authelia signs in: password and magic-link login are off (`SPARKY_FITNESS_DISABLE_EMAIL_LOGIN`
also closes email sign-up), and a person's first Authelia sign-in creates their
account. `SPARKY_FITNESS_DISABLE_SIGNUP` stays unset: it blocks every new user, the Authelia
ones too. Its startup log warns about open sign-up anyway; the account takeover it describes
needs email or magic-link sign-up, which are both off. The loopback site also answers 404 to
the sign-up and magic-link routes, so they stay closed whatever an upstream release does with
those switches. The `sparkyfitness-admins` group in [authelia.nix](../../../modules/authelia.nix)
makes its members admins. It is a confidential client posting `sparkyfitness/oidc-client-secret`
to the token endpoint, and Authelia holds its digest `authelia/sparkyfitness-client-secret-hash`.

## MCP

The backend serves MCP in-process at `/mcp`, authenticated with an API key made under the app's
settings; a read-only key gets only the tools that read. The agents reach it through [_mcp.nix](../../../modules/_mcp.nix)
with a full-access key, so they can change the diet as well as read it ([guests: agents](../guests/agents.md)); on a workstation, Claude Code passes
`SPARKYFITNESS_API_KEY` from the shell that starts it.

## Data and secrets

Its data is the `sparkyfitness_db` database on the shared [PostgreSQL](../../../modules/postgresql.nix),
which the backups dump. Upstream's module creates the owner role `sparky` with a password and
`CREATEROLE`, and the backend then creates the limited `sparky_app` role it runs queries as; both
log in over TCP on loopback with `sparkyfitness/db-password` and `sparkyfitness/app-db-password`.
Uploads and the app's own backups are `/srv/sparkyfitness`, owned by the pinned `sparkyfitness`
user, on the `/srv` backup root ([backups skill](../backups/SKILL.md)).
`sparkyfitness/encryption-key` encrypts the integration tokens (Withings, Garmin, the AI
providers) in the database: losing it means connecting each again. `sparkyfitness/auth-secret`
signs sessions: replacing it signs everyone out. All five reach the units through one
`sops.templates` env file.
