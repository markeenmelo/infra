# Xuxulo

[xuxulo.nix](../../../modules/xuxulo.nix) runs [Xuxulo](https://git.marcosmelo.dev/marcos/xuxulo),
the operator's Call of Cthulhu 7e table, on bastion through the NixOS module its own flake exports,
from the `xuxulo` tack pin on the forge's `master`. `nix run .#update` moves it to that head. The
package's build runs the app's unit tests, so a broken commit fails the build, not the deploy.

## Sign-in

The app has no login: it trusts `Remote-User` and `Remote-Groups`, so it sits behind `forwardAuth`
([proxy skill](../proxy/SKILL.md)) and a loopback guard admits only Caddy to its port. Authelia
admits `marcos` with two factors and the rest of the `xuxulo` group with a password alone; the
players have `oidc = false`, so they reach no other app ([identity.md](identity.md)). The Keeper
is whoever holds the `keeper` group.

Each player needs `authelia/USER-email` and `authelia/USER-password-hash` in
`secrets/hosts/bastion.yaml` before the deploy that adds them, or sops-nix fails the activation
(the hash command is in [identity.md](identity.md)):

```sh
sops set secrets/hosts/bastion.yaml '["authelia"]["USER-email"]' '"EMAIL"'
```

## State

Everything is one SQLite file under `/var/lib/private/xuxulo` (a `DynamicUser` unit), kept under
`/persist` and so in the nightly backups ([backups skill](../backups/SKILL.md)).
