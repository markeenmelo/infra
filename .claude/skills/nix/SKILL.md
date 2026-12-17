---
name: nix
description: "How this flake is organized (dendritic flake-parts + import-tree): where a module, host fact, fleet.* option, package pin, app, check or test goes, Nix merge and argument rules, package updates, and output-preserving refactors. Use before changing or adding any Nix, and when asking where something belongs."
---

# Nix

`flake.nix` holds only `flake-parts.lib.mkFlake` over `import-tree ./modules`, with the inputs
[tack](https://docs.manic.systems/tack) pins in [pins.toml](../../../.tack/pins.toml) and locks in
`.tack/pins.lock.json`. Every file under `modules/` is a flake-parts module for one concern, and
nothing Nix lives elsewhere but the package expressions under `pkgs/` and tack's generated resolver, `.tack/default.nix`, which the
`tack-resolver` check in [pins.nix](../../../modules/pins.nix) holds to the one in nixpkgs' `tack` source.
[flake-parts.nix](../../../modules/flake-parts.nix) lists the systems and loads the flake module
that makes `flake.modules.*` exist. [base.nix](../../../modules/base.nix) is what a host gets
before any role.
Background: [dendritic pattern](https://github.com/mightyiam/dendritic),
[module semantics](https://nixos.org/manual/nixos/stable/#sec-writing-modules).

## Placement

| Contribution | Owner |
|---|---|
| Every host / role / service | `flake.modules.nixos.base` / `server`, `desktop` / `flake.modules.nixos.SERVICE` |
| Operator user settings | `flake.modules.homeManager.base` (the shell and everyday tools) on every host `marcos` logs in to (`operator-login`) and the agents guest; `homeManager.dev` (Git, editors, dev tools) on the `desktop` role; `homeManager.desktop` for the Linux desktop |
| Host facts (system, addresses, keys, role flags) and imports | `modules/hosts/HOST/host.nix`; the files of `modules/hosts/HOST/` are the only writers of `fleet.hosts.HOST` |
| Hardware, disko, networking, host-only data | `modules/hosts/HOST/` |
| Cross-concern facts | Typed `fleet.*` options beside their owner; never `specialArgs` or `_module.args` |
| Package expression or pin set | `pkgs/NAME.nix`, outside `modules/`; other imported Nix is `modules/_NAME.nix`, and data a module reads sits in `assets/` |
| Apps, tests | Beside the feature they serve |
| Dev shell | `modules/dev-shell.nix`, plain `mkShellNoCC`; `nix fmt` through treefmt; git hooks through git-hooks.nix (`pre-commit.settings.hooks`), whose `pre-commit` check runs them on the whole tree |

Rules:

- A concern sets every class it touches (`nixos`, `homeManager`) in one file; a
  directory is organization only. Extend an existing owner before adding a file.
- Import = enable. No `enable` option, no `mkIf cfg.enable`, no wrapper over an upstream option.
- A `fleet.*` option exists only when two consumers set it differently. It is typed and has no
  guessed default. A fact a service contributes for another host to read is set inside the
  service's module, so dropping the import drops the fact.
- Name a module for a role or a service a host runs, so `host.nix` lists what the host runs. A
  named module reads its own host as `hosts.${config.networking.hostName}`; other hosts through
  role flags (`alwaysOn`, `telemetry`, `lan`, `unlock`) when several may hold the role, and by name
  only for a host the fleet has one of, bastion or edge.
- Ports, mounts, persisted paths and backup paths are declared beside the owning service.
- No helper library until a third copy of the code exists.

## New service checklist

Answer each before the module is done; a reviewer will ask otherwise.

- State and logs: which paths it writes, which of them go under `/persist` and with what
  owner and mode, which are deliberately lost on reboot. A user that owns data on a pool gets a
  pinned uid and gid, since a reinstall reallocates dynamic ids.
- Dependencies: what it needs at boot and at runtime (network, DNS, tailnet, another host, a
  secret), ordered with `after`/`wants`, and what happens when each is down. No single upstream
  for anything a certificate or a deploy needs.
- Secrets: how each reaches the unit (`LoadCredential`, `*File`, environment file), that it
  restarts the reader, and where it could leak (logs, query strings, argv, store).
- Reloads: how the upstream NixOS module applies a config change (reload or restart) and that
  nothing in the config disables it.
- Exposure: ports opened, on which interface, and what admits or denies traffic. A local port
  that answers without authentication gets a `fleet.loopbackGuards` entry
  ([loopback-guards.nix](../../../modules/loopback-guards.nix)). A container on podman's bridge
  gets a second one on its bridge (`podman0` for podman's default network) for its in-container
  port, which local processes reach directly.

## Nix rules

**Arguments** — request only what you use; inner modules take their own `lib`/`pkgs`. A host
follows the pin its `fleet.hosts.HOST.nixpkgs` names ([fleet.nix](../../../modules/fleet.nix)): the servers
`nixpkgs-stable`, on the current NixOS release, the rest `nixpkgs`, on unstable. Its MicroVMs build
from its package set and Home Manager from the pin paired with its nixpkgs
([desktop.nix](../../../modules/desktop.nix)), so a package a server runs comes from its own nixpkgs;
its deploy-rs activation wrapper does too, but for `activate-rs`, kept at the `deploy` CLI's
unstable build that drives it ([deploy.nix](../../../modules/deploy.nix)). Pins that follow
`nixpkgs` follow unstable, which matters only for packages taken from their outputs: the pins that
keep upstream's nixpkgs for its cache (Inputs) do, and a package built from a pin's own Nix files
takes the host's `pkgs` (Paseo). Every other pin a server uses gives only modules, but Rex, a
`shortcut:` in [rex.nix](../../../modules/rex.nix). No overlays
unless nixpkgs forces one, no `inputs.self` pass-through, no mixed package sets. `with` only for
capability imports.

**Merging** — no `//` anywhere: config shared between classes or hosts is a module both import,
and a value built from several parts is `lib.mkMerge [ … ]` or `lib.listToAttrs`.
`mkDefault` for policy a host may override; a non-obvious `mkForce` gets one sentence in the owning skill naming the attribute.
Extend an upstream default list at its priority: `mkDefault (mkAfter …)`.

**Inputs** — an input is a tack pin; a new one lists the transitive inputs it never uses in
`omit_inputs`. Since the flake itself declares no inputs, flake-parts' `inputs'` and `self.inputs`
are empty: read `inputs`. A package nixpkgs ships at the same release comes from nixpkgs, not a
pin (`tack`, `nix-update`, Noctalia, its greeter). One whose upstream flake is ahead of nixpkgs comes from a pin (Umbriel and its portal, whose pin follows our nixpkgs)
following its release tags, unless nixpkgs is close enough that its cached build beats compiling the pin (just-lsp). Where upstream publishes a binary cache, the pin keeps upstream's
nixpkgs, since the cache holds a package only as built against it, and tracks the branch upstream's CI caches when that is not a tag:
`llm-agents` (Claude Code, pi, the Cursor CLI and rtk from numtide's cache) and
Luciole (from Noctalia's cache, following release tags: each tag so far is an ancestor of upstream's `cachix` branch, the commits that cache has built, and a tag missing from it builds on bastion through `fallback`). Otherwise the pin is built against our nixpkgs, unless that build is too large to repeat (Zed)
or upstream says its flake is not for consumers (Tailscale), or upstream's build breaks against ours (Hermes, a `shortcut:` in [pins.toml](../../../.tack/pins.toml)). Paseo is built here, daemon and
Electron desktop app, from its pin's own Nix files: llm-agents' cached build had to be held to
the pin's release by hand, and nixpkgs trails it.
Substituters go in `nix.settings`, never flake `nixConfig`. A cache on the tailnet is often
asleep, so every host gives up on an unreachable one sooner than Nix's defaults
(`connect-timeout`, `download-attempts` in [base.nix](../../../modules/base.nix)), and `fallback` then
builds or tries the next cache; `download-attempts` applies to every download, not only substituters. Every host that reads
bastion's cache (`niks3-cache` in [niks3.nix](../../../modules/niks3.nix)) also trusts, after it and
cache.nixos.org, the caches the pins' upstreams publish: numtide's for llm-agents, nix-community's,
microvm's and Noctalia's. Edge builds only nixpkgs and reads neither, so a key it does not need
cannot sign its paths. A trusted key signs any path, not only its project's, and trusting one on the
workstations alone buys nothing: CI builds their closures on bastion, which serves them from niks3
first. So a cache is trusted on all those hosts or not at all.

**Apps** — every operator task is a flake app built with `writeShellApplication`; switch to
`writers.writePython3Bin` past ~100 lines or when it parses data. Only workflow YAML and `.envrc`
stay outside Nix.

**Checks** — a check that needs a host's `pkgs` sits under `flake.checks.${fleet.hosts.HOST.system}`;
one that needs only tools stays in `perSystem`. A check made for every NixOS host that runs a
service goes through [_host-checks.nix](../../../modules/_host-checks.nix) (name, enabled predicate, derivation). Prefer `runCommand` assertions on generated config
over `nixosTest`; the VM tests, `storage-PIN` in [storage.nix](../../../modules/storage.nix), one for each pin a host follows (`storage-perlless` for the
edge, on its pin), and `deploy-sudo-PIN` in [deploy.nix](../../../modules/deploy.nix), one for each pin a host follows, need KVM, which the CI job enables. The `apps` check builds
every flake app, which is what runs shellcheck on them. `pre-commit` runs every git hook in `pre-commit.settings.hooks` ([dev-shell.nix](../../../modules/dev-shell.nix)) over the whole tree in a fresh repository; a failure names the hook, and each hook's exclusions sit beside it there (`secrets/` for all, `.tack/default.nix` for deadnix and `.tack/*` and `repeated_keys` for statix). Its treefmt hook fails on unformatted Nix, OpenTofu, Luau, shell, TOML, JSON or YAML
([dev-shell.nix](../../../modules/dev-shell.nix)), leaving out `secrets/`, and on a workflow that actionlint (its shell through shellcheck) or zizmor, offline, rejects; their exceptions are in [actionlint.yaml](../../../.forgejo/actionlint.yaml) and [zizmor.yml](../../../.forgejo/zizmor.yml), which also turns off `excessive-permissions`: Forgejo ignores `permissions` and warns on it. Its rumdl hook fails on a relative Markdown link whose target is missing. The dev shell installs the hooks per worktree, except in a bare repository or one with `core.worktree`, which `extensions.worktreeConfig` would break: prek installs into `prek-hooks` under the worktree's git dir through a worktree `core.hooksPath` set only while it runs, since `git worktree add` copies the worktree config to the new worktree, and the shared `core.hooksPath` points at `prek-dispatch`, which runs the current worktree's hook if it has one. So a worktree that never entered the shell commits without hooks. CI's `pre-commit` check runs only the commit-stage hooks on the tree, not commitizen on commit messages or the branch guard.
What CI builds when: [README](../../../README.md#ci). A package that filters a source into the store while it is evaluated (a Python workspace read from a filtered copy of its source) cannot be evaluated read-only, so [check.yml](../../../.forgejo/workflows/check.yml) and the README's check commands evaluate every host's system once before `nix flake check --no-build`. Assertions guard
independently contributed policy, never a value against the expression that produced it.

**Language** — no `rec`; `inherit` over repetition; no `if` around whole attrsets (`mkIf`, `lib.optional`, `lib.optionals`, `lib.optionalString` instead).
A value computed from another option reads `config`, never a copy. Store paths come from
interpolating a derivation, never a literal `/nix/store` path or `builtins.currentSystem`; no
`--impure`, `getEnv` or import-from-derivation in anything a check or app evaluates.

**Options** — every declared option has a type and a description, camelCase except when it names
a package attribute; `enum` and `submodule` over `attrs`, `anything` or `raw`. No `mkEnableOption`.

**Style** — `lib.getExe`, relative paths, `enableStrictShellChecks` on units whose scripts are this
repository's. Comments follow [CLAUDE.md](../../../CLAUDE.md).

## Package updates

`nix run .#update` ([pins.nix](../../../modules/pins.nix)) is the only updater: it runs `tack update`, which moves a pin with a `tag` template
to its newest matching release tag and every other pin to its branch head (on a host with the
GitHub token, tack authenticates with it: [secrets](../operating/secrets.md)), then, in a fresh evaluation that reads the moved pins, the `update-pins` app. nix-update bumps `pkgs/caddy.nix` with its
hashes, against bastion's nixpkgs, which builds Caddy for it and edge, and [update-pins.sh](../../../assets/update-pins.sh) bumps what nix-update cannot see
(Caddy plugin versions, Grafana dashboard revisions, the CrowdSec hub commit, the JobOps, invidious-companion, MinusPod and Wallos image digests, tack's resolver after a tack bump, each OpenTofu
provider's constraint and lock). The `update` workflow runs it daily and opens the result as a pull request ([services: forgejo](../services/forgejo.md)). The operator reads the
diff before committing, above all `pins.lock.json` and plugin moves: the inputs on every host, the Noctalia plugins as `marcos` with the Tailscale operator, and the
Claude Code plugins as `marcos` in the agent guest (ponytail's also in pi and Cursor), and the Paseo plugins
`paseo-kit` and `better-paseo`, which follow their branches, in that guest's daemon with
every credential it holds ([guests: agents](../guests/agents.md));
a provider move needs a `tofu plan` with no changes. Updates take the newest release
at once, with no release-age cool-down: that read is the only gate. A source tree the fleet
fetches from a Git forge is a `type = "fetch"` pin, left at the default `fetch_mode`, whose eval
fetch gives the same store path as `fetchFromGitHub`; a package built from it is a `pkgs/NAME.nix`
that takes `src` from `inputs`. A release file is a `type = "fixed"` pin with a `tag` template, read
as `inputs.NAME`, its version from `pins.lock.json`. Only what a pin cannot lock is left to
nix-update: a build with its own dependency hash (Caddy with its plugins). Never hand-edit
`pins.lock.json`: the resolver fetches a locked input by `narHash`, so a revision bump without its
hash keeps the old tree where cached and fails elsewhere; `nix run .#tack -- update PIN` instead. Each pin keeps its
own version literal so only that line is rewritten.

## Refactor check

A refactor must not change what the hosts build. Run this at the base and on the branch; the two
outputs must be identical:

```sh
nix eval --json .#nixosConfigurations --apply 'builtins.mapAttrs (_: h: h.config.system.build.toplevel.outPath)'
```

Write the output outside the checkout.
