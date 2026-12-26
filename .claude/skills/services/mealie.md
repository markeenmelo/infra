# Mealie

[mealie.nix](../../../modules/services/mealie.nix) runs nixpkgs' Mealie, the recipe book and meal planner,
at `recipes.DOMAIN` through the LAN proxy, on the LAN and the tailnet only
([proxy skill](../proxy/SKILL.md)).

## Sign-in

Only Authelia signs in. Mealie seeds an admin `changeme@example.com` with a password
published in its docs on first start. `ALLOW_PASSWORD_LOGIN` only hides the form, and its
token route still takes passwords, so `SECURITY_MAX_LOGIN_ATTEMPTS` is 0: every password
login then counts as locked out before the password is checked, and that account cannot be
used. A person's first Authelia sign-in creates their Mealie user, and the `mealie-admins`
group in [authelia.nix](../../../modules/services/authelia.nix) makes them an admin; Mealie refuses
a sign-in whose `email_verified` claim is false. It is a confidential client: Mealie reads
`mealie/oidc-client-secret` from a `sops.templates` env file, and Authelia its digest
`authelia/mealie-client-secret-hash`.

## MCP

Hermes's health bot reads and writes recipes, plans and shopping lists with an API token of its operator's account
([guests: hermes](../guests/hermes.md#the-health-bot)).

## Data

Recipes, plans and users are the `mealie` database in the shared
[PostgreSQL](../../../modules/services/postgresql.nix), dumped by the backups. Recipe images and its other
files sit in `/var/lib/private/mealie`, its `DynamicUser` state directory, kept under `/persist`.
