# Dorian

[dorian.nix](../../../modules/services/dorian.nix) runs the Discord slash-command bot
[Cthulu-Dice-Roller](https://github.com/markeenmelo/Cthulu-Dice-Roller) (`/croll`) as a
`DynamicUser` unit on bastion. The package is [pkgs/dorian.nix](../../../pkgs/dorian.nix),
built from the `dorian` tack pin, frozen because the bot is finished (`nix run .#tack -- update dorian` moves it), and the
`py-cord` pin, which `nix run .#update` moves to PyPI's newest stable release.

## Secrets

`dorian/token` in `secrets/hosts/bastion.yaml` is the Discord bot token (`DORIAN_TOKEN`). The unit
reads it from a `sops.templates` environment file and restarts when it changes.

```sh
read -rs t && printf %s "$t" | jaq -R . |
  sops set --value-stdin secrets/hosts/bastion.yaml '["dorian"]["token"]'; unset t
```
