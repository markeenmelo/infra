# infra

The whole configuration of a one-operator home fleet: the NixOS hosts, the
Tailscale, Porkbun, UniFi and Oracle Cloud setup in OpenTofu, and their secrets as SOPS ciphertext. It is public
to be read; nothing here is meant to be reused as is.

## Hosts

| Host | System | Role | Builds on |
|---|---|---|---|
| `bastion` | x86_64-linux | Home server: LAN and public proxy, identity, apps, the Git forge (Forgejo), storage, monitoring, backups, remote builder, the fleet's binary cache (niks3 on Garage), a LiteLLM proxy to ChatGPT, MicroVMs (agents, hermes) | itself |
| `edge` | aarch64-linux | Public HTTPS edge (Oracle Cloud instance): passes TLS through to bastion unread; encrypted, unlocked over SSH | itself |
| `thinkpad` | x86_64-linux | Operator laptop | bastion |
| `beast` | x86_64-linux | Operator gaming desktop | bastion |
| `inspiron` | x86_64-linux | Ian's kiosk on the Kids VLAN: Steam Big Picture with Minecraft | bastion, through the deploying admin host |

## Quick start

The dev shell provides `sops`, `openssl`, `mkpasswd`, `jaq` (jq in Rust), the formatter and the git hooks of [git-hooks.nix](https://github.com/cachix/git-hooks.nix), which it installs in this repository: treefmt, deadnix, statix, checks for merge markers, large files, case conflicts, symlinks, shebangs, private keys and secrets (ripsecrets), valid JSON, TOML and YAML, trailing whitespace and final newlines, Nix diagnostics (nil, nixf-diagnose), OpenTofu lint (tflint), workflow schema (action-validator), Markdown lint (rumdl) and pinned source links (check-vcs-permalinks) on commit, a Conventional Commits message, and no commit straight on `dev` or `main`. Each task
is a flake app (`nix flake show` lists them with a description) or a Nix command:

```sh
direnv allow                       # or: nix develop
nix eval --json .#nixosConfigurations --apply 'builtins.mapAttrs (_: host: host.config.system.build.toplevel.drvPath)' > /dev/null
nix flake check --no-build --all-systems --option allow-import-from-derivation false
                                   # the two lines above: evaluate every host and every check, building nothing
nix fmt                            # format every file
nix run .#trust                    # rewrite the trust snapshot after changing logins, sudo, a firewall or secrets
nix run .#update                   # move every pin, then rewrite the trust snapshot
nh os switch .                     # switch the laptop you are on to this checkout
nix run .#deploy -- bastion        # activate the committed checkout on bastion over the tailnet
nix run .#tofu -- unifi plan       # plan an OpenTofu project
```

## Layout

- `flake.nix` takes its inputs from the [tack](https://docs.manic.systems/tack) pins in
  [`.tack/pins.toml`](.tack/pins.toml) and imports every file under [`modules/`](modules/) with
  flake-parts and import-tree. Each file is one concern and sets every class it touches: NixOS
  and Home Manager. Importing a module enables it; there are no `enable` options.
- [`pkgs/`](pkgs/): package expressions the modules call; [`assets/`](assets/): data and scripts they read.
- [`modules/hosts/`](modules/hosts/): each host's facts, hardware, disk layout and the roles it
  imports.
- [`opentofu/`](opentofu/): the Tailscale policy, the public DNS records, the UniFi network and the
  Oracle Cloud instances.
- [`secrets/`](secrets/): SOPS files, ciphertext only; [`.sops.yaml`](.sops.yaml) names who
  can decrypt each.
- [`.claude/skills/`](.claude/skills/): how each part works and the rules it follows, one skill
  per area; the [nix skill](.claude/skills/nix/SKILL.md) says where a module, option, package pin,
  app or check goes. [CLAUDE.md](CLAUDE.md) holds the agents' rules and the decided stack.
  [TODO.md](TODO.md) lists the work to come.

## Secrets

Only ciphertext is committed. The operator decrypts with the age key in
`~/.config/sops/age/keys.txt`, each host with its SSH host key; `.sops.yaml` has one exact rule per
file.

```sh
sops edit secrets/hosts/HOST.yaml              # change values
sops updatekeys -y secrets/shared/login.yaml   # after a .sops.yaml rule change
```

A unit's secret is declared as `sops.secrets.NAME` beside the unit that reads it, in the same
commit as the ciphertext. The `secrets` check fails on plaintext or on recipients that differ from
the rule. Which file holds which key, delivery and rotation: the
[operating skill: secrets](.claude/skills/operating/secrets.md).

## Deploying

Every NixOS host is a deploy-rs node reached over the tailnet as the `deploy` account, with magic
rollback: an activation that breaks the SSH path reverts by itself. The app refuses uncommitted
tracked changes.

```sh
nix run .#deploy -- HOST           # activate the committed checkout
nix run .#deploy -- HOST --boot    # set the boot default only; no rollback
nix run .#reboot -- HOST
nix run .#deploy -- workstations   # the online hosts of a group: servers, workstations or all
nix run .#unlock -- edge           # send the disk passphrase to the edge waiting in its initrd
nh os switch .                     # the laptop switches itself
```

Who builds what, the deploy account and recovery: the [operating skill: deploy](.claude/skills/operating/deploy.md).

## Bootstrap

A host's first activation is a nixos-anywhere install from an installer image, not a deploy. It
wipes the disk, and it carries the host's SSH and tailnet identity so sops-nix decrypts on first
boot.

```sh
nix run .#enroll -- HOST                          # a new host: make its identity on this machine
nix run .#install -- HOST USER@ADDRESS IDENTITY   # a new host, with the directory enroll named
nix run .#install -- HOST root@ADDRESS /mnt/old/persist   # a reinstall, identity carried off the old disk
```

The steps around these commands: the [operating skill: deploy](.claude/skills/operating/deploy.md#install); the
[hosts skill](.claude/skills/hosts/SKILL.md) covers each host's hardware ([edge](.claude/skills/hosts/edge.md) also
resizes its instance for the install).

## Adding a host or a system

1. Give the host a tag in `enrollment` in [opentofu/tailscale](opentofu/tailscale/main.tf) and
   apply, which mints its tailnet key ([opentofu skill](.claude/skills/opentofu/SKILL.md)).
2. `nix run .#enroll -- HOST` prints the three facts its configuration needs: the age recipient, the
   tailnet address and the initrd host key.
3. Add the recipient and a `hosts/HOST.yaml` rule to `.sops.yaml`
   ([operating skill: secrets](.claude/skills/operating/secrets.md#new-host)), then create the file with the
   `tailscale-auth-key` every NixOS host declares
   ([operating skill: tailnet](.claude/skills/operating/tailnet.md#auth-key)). The key `enroll` spent will do,
   since it is ignored once the node is logged in, but it is no fallback if the host rejects its
   enrolled login on first boot: rotate the key first to have one
   ([operating skill: deploy](.claude/skills/operating/deploy.md#install)).
4. Write `modules/hosts/HOST/`: `host.nix` (facts and the roles it imports), `hardware.nix` and
   `disko.nix`, `git add` them, and run the two check commands of the [quick start](#quick-start).
5. Install as in [Bootstrap](#bootstrap), add the host to the table above, and delete the identity
   directory once it answers on the tailnet.

A new system is a value in `systems` ([flake-parts.nix](modules/flake-parts.nix)) and in the
`system` type ([fleet.nix](modules/fleet.nix)). A host whose system bastion cannot build builds
itself, and CI builds it only once [check.yml](.forgejo/workflows/check.yml) has a runner for it.

## CI

[check.yml](.forgejo/workflows/check.yml) runs on bastion's Forgejo runner ([services: forgejo](.claude/skills/services/forgejo.md#ci-runner)) and has two jobs. `eval` runs on every pull request, on `main` and on a manual run: every
system and check evaluates, the cheap `format`, `secrets`, `links` and `pre-commit` checks build, the trust snapshot is compared, and the OpenTofu
projects validate; a pull request that changes only Markdown builds just the cheap checks, evaluating nothing else, and skips `linux`, since only those checks read it (`pre-commit` also runs hooks that read no Markdown, but takes seconds, so they come along). `linux` runs
only on the promotion, the pull request from `dev` into `main`, and on a manual run, and builds every x86_64 check, the unchanged ones already in bastion's store; what it builds, bastion's daemon builds, and the post-build hook uploads it to the binary cache. `main` only moves by merging a promotion, so its push runs `eval` alone, and a manual run (`tea api '/repos/{owner}/{repo}/actions/workflows/check.yml/dispatches' -f ref=main`) builds every check of `main` when a promotion merged with a failed or cancelled `linux`. The aarch64-linux host `edge` is evaluated, not built. The `workstations` deploy group's system closures (`deploy-activate-HOST` and `deploy-schema-HOST`, which hold it) are left out too: bastion's prebuild builds the system itself whenever `main` moves and a failure raises the unit-failure alert, so a broken workstation build is found on `main`, not before. Their other checks still build.

Changes reach `main` in two steps on the forge, and nobody pushes `dev` or `main` directly: agents and the operator open pull requests into `dev`, which
[guard.yml](.forgejo/workflows/guard.yml), `eval` and the review bot gate, and one that changes a path in `owned`
([forgejo.nix](modules/forgejo.nix)) merges only by the operator, once the same checks pass; the operator then approves and
merges a pull request from `dev` into `main`, where `linux` builds what changed; `main` is what gets deployed.

GitHub keeps a copy of `main` alone, which the forge's push mirror updates on every merge ([services: forgejo](.claude/skills/services/forgejo.md#protection-and-settings)).
