# Xuxulo

[xuxulo.nix](../../../modules/services/xuxulo.nix) runs [Xuxulo](https://git.marcosmelo.dev/marcos/xuxulo),
the operator's Call of Cthulhu 7e table, on bastion through the NixOS module its own flake exports,
from the `xuxulo` tack pin on the forge's `master`. `nix run .#update` moves it to that head. The
package's build runs the app's type check and unit tests, so a broken commit fails the build, not the
deploy. Its CI and dependency updates: [forgejo](forgejo.md#projects).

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

## Video

The `livekit` module in [xuxulo.nix](../../../modules/services/xuxulo.nix) runs LiveKit on edge. Signalling
(`wss://video.DOMAIN`) goes through bastion's public proxy, with Xuxulo's countries, and on to
edge's LiveKit port over the tailnet, which edge's firewall admits from bastion alone. Media goes
straight to edge's public address, on LiveKit's TCP port and UDP range, which the Oracle border and edge's
firewall open to anyone ([opentofu skill](../opentofu/SKILL.md#oracle)). No country filter applies
there; LiveKit admits only a room token Xuxulo signed. The browsers encrypt video and sound end to end with a key Xuxulo hands each player beside the token (kept in its SQLite file, so in the backups), which LiveKit never gets: edge relays frames it cannot read, and sees only who is in the room, who speaks and when. A browser that cannot encrypt is refused, and a tab loaded before a deploy that changes the client cannot see or hear the others until it reloads. There is no TURN server: a player whose
network blocks both of them gets no video. Video closes at night for everyone, a call still running included, and the table for whoever is outside the LAN and the tailnet ([proxy skill](../proxy/SKILL.md)).

The API secret is `secret` in `secrets/shared/livekit.yaml`, readable by edge and bastion; the key
name, `xuxulo`, is not secret. Both units restart when it changes. Rotating it:

```sh
nix run nixpkgs#openssl -- rand -base64 32 | tr -d '\n' | jaq -R . |
  sops set --value-stdin secrets/shared/livekit.yaml '["secret"]'
```

Then deploy edge and bastion.
