# Deploy

[deploy.nix](../../../modules/operating/deploy.nix) turns every `fleet.hosts` entry into a deploy-rs node
reached by its MagicDNS name as the `deploy` account. That account is root-equivalent: it is a
Nix trusted user so unsigned closures can be copied in, and sudo (sudo-rs, on every host) lets it run any store path's
`activate-rs`, run `rm` on any path (sudo-rs takes no pattern in an argument, so the rollback canary's rule cannot be narrower), reboot and power off; the `deploy-sudo` VM test in deploy.nix runs the canary removal and an `activate-rs` as the account and checks that other commands are refused. Its key is therefore a root key on every host and is not the
operator's login key ([_operator-key.nix](../../../modules/operating/_operator-key.nix)): its private half lives only in the operator's
Bitwarden SSH agent, which asks before each use. The other path to root is `marcos`, who logs in
on bastion and the workstations with the login key (`operator-login` in [access.nix](../../../modules/operating/access.nix)) and runs sudo with
the password, so root there needs either the deploy key with its Bitwarden prompt or the login key plus the
password. Inspiron and surface each take a password of their own ([secrets](secrets.md)), and edge has no `marcos` at all ([hosts: edge](../hosts/edge.md)), so the public host holds no password hash and its only way to root is the deploy key.
[server.nix](../../../modules/operating/server.nix) sets `security.sudo-rs.execWheelOnly`, so no service account can run
sudo on a server; `deploy` is in `wheel` there only to run the wrapper, and since `wheel`'s own rule asks for a
password `deploy` does not have, it still runs only the commands listed below. IPv6 stays on host-wide, also for the
sake of deploys: MagicDNS answers with each node's tailnet IPv6 address, and a peer that tries it first
against a host with IPv6 off waits out a connect timeout that can outlast the rollback confirm;
the uplinks refuse IPv6 per link instead. Magic rollback and auto rollback stay on: a profile
that breaks the SSH path reverts after the confirm timeout. `--boot` is the exception: deploy-rs
activates it without the confirm step, so a boot that fails is recovered from the Limine menu. It is also the only way to
ship a change that drops or narrows a preserved path still in use, such as a home a lingering user's processes hold: the
switch cannot stop the busy bind mount (`Failed to stop home-marcos.mount`), exits 4, and magic rollback then fails the same
way on the new mount, so deploy it with `--boot` and reboot. `nix flake check` carries the
deploy-rs schema and activation checks per host (`deploy-schema-HOST`, `deploy-activate-HOST`), so CI rebuilds only the hosts a change touches. Every host prints dix's
package diff between the running and the new system at each activation, `--dry-activate`
included. The `deploy` binary and `activate-rs` are
nixpkgs' package, taken from the binary cache ([deploy.nix](../../../modules/operating/deploy.nix)), and the input supplies only its library.

`deploy` builds on the target (`remoteBuild` in [deploy.nix](../../../modules/operating/deploy.nix)) unless the target
neither builds locally nor sends builds out. Bastion and the edge build themselves. ThinkPad and beast import
`remote-builds` from [builder.nix](../../../modules/operating/builder.nix), whose only build machine is bastion, so a deploy of
either has its own daemon send the build to bastion and fetch the result; `max-jobs = 0` prevents a local
build when bastion is unreachable. Inspiron and surface have `max-jobs = 0` and no builder key: `deploy` builds them on the
deploying admin machine, which sends the build to bastion, receives the closure and pushes it with
`--substitute-on-destination`, so they fetch what they can from bastion's niks3 cache.
Bastion's `builder` trusts the admin clients' build keys (`builderKeys`) alone: the edge builds itself, and the
tailnet policy keeps it off the cache ([opentofu skill](../opentofu/SKILL.md)), so a compromised edge
cannot reach bastion's store. A build key is a trusted user on bastion, and whatever it builds is signed
and served to every workstation, so a stolen build key is root on bastion without the deploy key's
Bitwarden prompt. That is accepted: Nix refuses remote builds from an untrusted user
(`you are not privileged to build input-addressed derivations`), and the key is readable only by root on
an admin client. `niks3-cache` and `remote-builds` read bastion's niks3 cache, so a cleaned store refills
from bastion instead of rebuilding.
Bastion's daemon runs every remote build, the agents guest's store image and CI under one CPU share, one
memory cap and one pool of build users, so only `max-jobs` builds run at once across all clients
([hardware.nix](../../../modules/hosts/bastion/hardware.nix)): the rest wait for a free build user, and a
build that, with the other running beside it, outgrows the cap fails on the client as an OOM kill, though
bastion has free memory.
Every host keeps its two newest system generations and collects the rest weekly
([base.nix](../../../modules/nix/base.nix)) through `nix-gc`, which first deletes the older system generations.
Bastion collects daily in the early hours in Toronto, away from the evening merges whose pull
request checks it would cut into ([builder.nix](../../../modules/operating/builder.nix)), and the CI crons,
which name Toronto's time zone too, are scheduled after it, so their builds begin on a collected store
and the collection Nix starts on its own below `min-free` stays rare. Any collection, the scheduled
one included, can delete paths a running CI evaluation reads, since `nix flake check --no-build`
evaluates read-only and holds no GC root; the `check` job roots the pins and the flake's source for
its length (`pinSources` in [pins.nix](../../../modules/nix/pins.nix)), registering each source as a
root rather than building anything, so the cache uploads nothing for it. The inputs tack resolves
for a pinned flake and the sources an evaluation filters into the store stay exposed (the
`shortcut:` in [check.yml](../../../.forgejo/workflows/check.yml)), and a check that fails on such a
missing store path is re-run.
The binary cache ([services: niks3](../services/niks3.md)) keeps what
bastion built, since builds are uploaded as they finish.

```sh
nix run .#deploy -- HOST            # a revision on main whose check passed
nix run .#deploy -- HOST --boot     # set the boot default only, no activation
nix run .#deploy -- servers         # bastion and edge; also workstations, or all
nix run .#reboot -- HOST            # reboot as deploy, e.g. after --boot
nix run .#shutdown -- HOST          # power off as deploy
nix run .#wake -- edge              # edge through the Oracle API; bastion and beast wake from the UniFi console (unifi.ui.com)
nix run .#unlock -- HOST            # send the disk passphrase to a host waiting in its initrd (hosts skill, edge.md)
```

The `deploy` app refuses a run that names no host or group, has uncommitted tracked changes, deploys a revision not on `origin`'s `main` (it does not read check statuses: the issue a failing `main` opens says not to deploy it; `--dry-activate` included, since a dry activation still runs the revision's activation script as root; when a merge breaks the forge itself, deploy bastion at the last good revision of `main`, which is still on it, and fix forward once the forge is back), or passes
any flag outside its allow list, so none can skip the checks, turn a rollback off, stretch the confirm timeout or set SSH options; `nix-gc` keeps the newest two generations, so
the previous one stays in the Limine menu. Each node carries a deploy-rs group, `servers` for an
`alwaysOn` host and `workstations` for the rest; a group deploys its online hosts in one run with
`--groups`, building concurrently and activating one after another, and a failure rolls back the
hosts already activated. "Online" comes from `tailscale status` on the deploying machine, the
coordination server's view, so a host switched off a minute ago may still count and fail the run.

Who runs a deploy: [CLAUDE.md](../../../CLAUDE.md#autonomy). A deploy
that changes SSH, firewall, Tailscale, users, sudo or this module is an access change. The first
activation of a host is a nixos-anywhere install, not a deploy. The installed generation has no
deploy-rs activation files, so the first deploy after an install cannot roll back to it: a failed
activation leaves the new configuration running with the profile pointing at the old generation,
until a deploy succeeds. Any failed unit fails the activation, so setup units stay idempotent and
do not fail on an outside service being down. A host without a tailnet
connection is unreachable to deploy-rs by design. No server accepts a console login or runs a getty, so recover
by booting the previous generation from the Limine menu on the provider or physical console, or
reinstall from the installer image as below.

## Install

[install.nix](../../../modules/operating/install.nix) wraps nixos-anywhere for a host booted into an
installer image with its old disk mounted read-only: it copies the host's `fleet.carry` paths
(each module that holds an identity or key adds its own; `grep -rn fleet.carry modules`) out of the old persist tree into an `--extra-files` tree, both under
`/persist` and at their live paths, since the installer reads some of them (Limine signs with
`/var/lib/sbctl`) before Preservation exists; the root copy is gone on first boot. It then
unmounts the old disk, partitions with the host's disko layout and installs its configuration,
so the host keeps its SSH identity and its tailnet node, and sops-nix can decrypt on first boot.
A path that holds the only copy of a key goes in `fleet.carry` beside its owner, so no install
can forget it. Fleet hosts
admit no root login and no SSH off the tailnet ([ssh.nix](../../../modules/operating/ssh.nix)), except the
edge's initrd unlock listener ([unlock.nix](../../../modules/hosts/unlock.nix)), so a
reinstall always goes through the installer image, where root is the login. ssh.nix and the guests' [_microvm-guest.nix](../../../modules/guests/_microvm-guest.nix) turn
forwarding off, and [rex.nix](../../../modules/desktop/rex.nix) turns local TCP and socket forwarding back on
for `marcos` alone, which Rexia and Retty attach without: only a jump host set in Retty or a forward made by hand uses it; a holder of the operator's key
can therefore forward to anything the host reaches, as that user. The disk is wiped;
it is an access change.

A new host has no old disk to carry from, and its facts need three values before its
configuration evaluates: the age recipient its secrets file is encrypted to, its tailnet address,
and the host key its initrd presents. The `enroll` app in install.nix makes that identity on the
operator's machine and prints the three: it generates the SSH host key, a separate initrd host
key and the post-quantum age key whose recipient it prints ([secrets.md](secrets.md#identities)), then logs a throwaway userspace `tailscaled` into the tailnet under the host's name with
the host's enrollment key ([tailnet.md](tailnet.md)), which spends the key, and stops
it. The directory it names holds the private halves laid out under `persist/`, so the node key
and host key never touch the provider's stock image. It sits beside the operator's sops key,
under `~/.config/sops`,
since it is the only copy until the host has booted. The install takes it as ROOT, stages it under `/persist` and at the live paths as for a reinstall, and leaves it
in place, since a finished install proves nothing about the first boot; the operator deletes it
once the host answers on the tailnet. Losing it before then means enrolling again and changing
the three facts. The recipient also goes into `.sops.yaml` ([secrets.md](secrets.md#new-host)).
`install` refuses an identity directory not named after HOST, as `enroll` names it, and one that lacks a `fleet.carry` path, so a directory made before a path joined the
list gets it by hand first; for the age key, `age-keygen -pq -o IDENTITY/persist/var/lib/sops-nix/key.txt`,
whose recipient goes into `.sops.yaml`.

```sh
nix run .#enroll -- HOST            # after the tailscale project minted HOST's enrollment key
ssh root@ADDRESS 'mkdir -p /mnt/old && mount -o ro /dev/DISK-PART /mnt/old'
nix run .#install -- HOST root@ADDRESS /mnt/old/persist
nix run .#install -- HOST USER@ADDRESS IDENTITY   # a new host, with the directory enroll named
```

An encrypted old disk is opened first, with `cryptsetup open /dev/DISK-PART old` and
`/dev/mapper/old` as the mounted device; disko closes the mapping before it wipes the disk, and
asks for the new passphrase on the terminal.

ADDRESS is the host's public or LAN address, not its MagicDNS name, since the tailnet node is replaced
during the install. The installer presents its own host key, so `ssh-keygen -R ADDRESS` first
and accept the new one; the carried key returns with the installed system. Rotate the host's auth key first ([tailnet.md](tailnet.md)) in
case the carried state is rejected; the key in the host file is only read when
`/var/lib/tailscale` holds no login.
