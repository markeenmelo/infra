# Minecraft

[minecraft.nix](../../../modules/services/minecraft.nix) runs two creative-mode servers on bastion for
Ian and the operator, through [nix-minecraft](https://github.com/Infinidoge/nix-minecraft)'s NixOS module:
`creative` on Fabric, and `godzilla` on Forge. Each matches the Prism instance that joins it.
[_minecraft.nix](../../../modules/desktop/_minecraft.nix) holds what the two sides must share: the game and
loader versions, the mods and the ports, so a bump ([inspiron](../hosts/inspiron.md#minecraft)) deploys to
bastion and the clients together, or the clients are refused. `creative` loads those mods with
Fabric API and Forge Config API Port, copied from the client pack, whose other mods are for clients.
nix-minecraft has no Forge server, so [forge-server.nix](../../../pkgs/forge-server.nix) runs Forge's own
installer in a fixed-output derivation; a Forge bump needs its new `hash`.

The servers run from 9:00 to 21:00 (`opens` and `closes`): timers start and stop them, and an
`ExecCondition` skips any start outside those hours, so a boot or a deploy at night leaves them off.

## Access

The servers run in offline mode, the operator's choice: whoever connects picks any name, an operator's
included. The whitelist, which Minecraft 26.3 turns on by default, is off, since it would match those same
unverified names. What stands in for the sign-in is the network: the tailnet admits `tag:kid` and the
operator machines to the ports, and the units' `IPAddressAllow` names those hosts alone. That filter also
keeps bastion's own processes out, in place of a loopback guard, and the third-party mods away from
the LAN, bastion's other services and the internet.

Offline mode derives a player's id from the name, capitals included, so a player's inventory,
operator rights and tamed animals belong to that exact name, not to the Microsoft account. A world from
single player keeps its player files under the account's id until they are renamed to the offline one.
`op NAME` for a player who is not connected lowercases the name and so grants another id: run it while
they are in the game. Operator rights, which WorldEdit needs, live in each server's `ops.json`. The
console is a pipe, and its output is in the journal:

```sh
echo 'op NAME' | sudo tee /run/minecraft/creative.stdin
journalctl -fu minecraft-server-creative
```

## Data

Each server's directory is under `/srv/minecraft` on the `apps/minecraft` dataset, which is snapshotted
hourly and is a backup root ([backups skill](../backups/SKILL.md)); its world is `world`. The dataset is made by
hand and must exist before bastion's deploy: the servers require its mount, and both restic jobs
fail on a root they cannot snapshot. To replace a world, stop the unit, swap `world` and `chown -R minecraft:minecraft` it.
Removing a mod removes its blocks and creatures from the world for good.
