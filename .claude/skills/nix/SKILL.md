---
name: nix
description: "How this flake is organized (dendritic flake-parts + import-tree): where a module, host fact, fleet.* option, package pin, app, check or test goes, Nix merge and argument rules, package updates and the vulnix vulnerabilities report, and output-preserving refactors. Use before changing or adding any Nix, and when asking where something belongs."
---

# Nix

`flake.nix` holds only `flake-parts.lib.mkFlake` over `import-tree ./modules`, with the inputs
[tack](https://docs.manic.systems/tack) pins in [pins.toml](../../../.tack/pins.toml) and locks in
`.tack/pins.lock.json`. Every file under `modules/` is a flake-parts module for one concern, and
nothing Nix lives elsewhere but the package expressions under `pkgs/` and tack's generated resolver, `.tack/default.nix`, which the
`tack-resolver` check in [pins.nix](../../../modules/nix/pins.nix) holds to the one in nixpkgs' `tack` source.
[flake-parts.nix](../../../modules/nix/flake-parts.nix) lists the systems and loads the flake module
that makes `flake.modules.*` exist. [base.nix](../../../modules/nix/base.nix) is what a host gets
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
| Module file | `modules/SKILL/`, the folder named for the skill that owns it; `backups.nix` and `opentofu.nix`, each a skill's only module, sit in `modules/` itself |
| Package expression or pin set | `pkgs/NAME.nix`, outside `modules/`; other imported Nix is `_NAME.nix` in the folder of its owner, and data a module reads sits in `assets/` |
| Apps, tests | Beside the feature they serve |
| Dev shell | `modules/nix/dev-shell.nix`, plain `mkShellNoCC`; `nix fmt` through treefmt, which the `format` check runs on the whole tree |

Rules:

- A concern sets every class it touches (`nixos`, `homeManager`) in one file; a
  directory is organization only. Extend an existing owner before adding a file.
- Import = enable. No `enable` option, no `mkIf cfg.enable`, no wrapper over an upstream option.
- A `fleet.*` option exists only when two consumers set it differently, or when a fact set once
  is read from another file and no typed upstream option holds it (a port, the domain). It is typed and has no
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
  owner and mode, which are deliberately lost on reboot. A `DynamicUser` unit's directory is kept with
  [_private-state.nix](../../../modules/hosts/_private-state.nix), whose owner applies only when it is created: a deploy that changes any tmpfiles rule reapplies them all under the running units. A user that owns data on a pool gets a
  pinned uid and gid, since a reinstall reallocates dynamic ids.
- Dependencies: what it needs at boot and at runtime (network, DNS, tailnet, another host, a
  secret), ordered with `after`/`wants`, and what happens when each is down. No single upstream
  for anything a certificate or a deploy needs.
- Secrets: how each reaches the unit (`LoadCredential`, `*File`, environment file), that it
  restarts the reader, and where it could leak (logs, query strings, argv, store).
- Reloads: how the upstream NixOS module applies a config change (reload or restart) and that
  nothing in the config disables it.
- Exposure: ports opened, on which interface, and what admits or denies traffic. A
  `fleet.web.apps` entry on `127.0.0.1` is guarded to Caddy and its `localClients`
  ([caddy.nix](../../../modules/proxy/caddy.nix)); name every other local account that calls it there,
  the app's own included when its unit probes itself, giving a dynamic one a fixed uid. Any other local port that answers without authentication gets a `fleet.loopbackGuards` entry
  ([loopback-guards.nix](../../../modules/proxy/loopback-guards.nix)).

## Nix rules

**Arguments** — request only what you use; inner modules take their own `lib`/`pkgs`. Every host,
its MicroVMs and Home Manager follow the one `nixpkgs` pin, on unstable
([fleet.nix](../../../modules/nix/fleet.nix)), and `[all_follow]` in [pins.toml](../../../.tack/pins.toml)
points every input named `nixpkgs` at it, but in a pin with `exclude_follow = ["nixpkgs"]` (Inputs). No overlays
unless nixpkgs forces one, no `inputs.self` pass-through, no mixed package sets. `with` only for
capability imports.

**Merging** — no Nix `//` in code we write (tack's generated `.tack/default.nix` is not ours, and a `//` inside a string Nix writes out, for jq, a shell or sed, is not Nix): config shared between classes or hosts is a module both import,
and a value built from several parts is `lib.mkMerge [ … ]` or `lib.listToAttrs`.
`mkDefault` for policy a host may override; a non-obvious `mkForce` gets one sentence in the owning skill naming the attribute.
Extend an upstream default list at its priority: `mkDefault (mkAfter …)`.

**Inputs** — an input is a tack pin ([Pins](#pins)). Since the flake itself declares no inputs, flake-parts' `inputs'` and `self.inputs`
are empty: read `inputs`. A package nixpkgs ships comes from nixpkgs, for cache.nixos.org's
build, even when its upstream flake is ahead: rtk, Umbriel and its portal, Luciole, niks3, deploy-rs,
`tack`, Noctalia. A pin then supplies only what nixpkgs lacks, the module (Umbriel's
and Luciole's Home Manager modules, beside nixpkgs' packages; niks3's NixOS module); the
Umbriel pin is frozen at the package's minor release ([Pins](#pins)). The one exception is `vulnix`, whose frozen pin replaces the source of nixpkgs' package until its next release ([vulnerabilities.nix](../../../modules/nix/vulnerabilities.nix) asserts the version; the `shortcut:` in [pins.toml](../../../.tack/pins.toml) says why). Claude Code, its ACP adapter,
Paseo, its desktop app and Hermes come from the `llm-agents` pin, which nixpkgs trails by days
on a model release (Paseo lists the models it offers itself), and that pin, like `rexia`, keeps upstream's nixpkgs so its build is the one
upstream's cache holds; the `paseo` pin supplies only Paseo's NixOS module, frozen at the minor
release of llm-agents' Paseo, and the `hermes-agent` pin Hermes's module, plugin catalog and desktop app. A package nixpkgs lacks comes from a pin built against our nixpkgs, unless that build is too large to repeat (Zed)
or upstream says its flake is not for consumers (Tailscale), or upstream's build breaks against ours (Hermes Desktop, a `shortcut:` in [pins.toml](../../../.tack/pins.toml)).
Substituters go in `nix.settings`, never flake `nixConfig`. A cache on the tailnet is often
asleep, so every host gives up on an unreachable one sooner than Nix's defaults
(`connect-timeout`, `download-attempts` in [base.nix](../../../modules/nix/base.nix)), and `fallback` then
builds or tries the next cache; `download-attempts` applies to every download, not only substituters. Bastion, the builder
([builder.nix](../../../modules/operating/builder.nix)), trusts after niks3 and cache.nixos.org the caches
upstreams publish: nix-community's, microvm's, Numtide's, Rexia's, Noctalia's (which also holds Umbriel, its portal and Luciole) and the CUDA team's (NVIDIA's driver, whose license keeps it off cache.nixos.org). Every other host gets
those paths only through niks3 (`niks3-cache` in [niks3.nix](../../../modules/services/niks3.nix)), and edge,
which builds only nixpkgs, reads none of them. A trusted key signs any path, not only its project's,
so a cache earns trust only by saving a build bastion would repeat (Noctalia's is the operator's exception, kept for a move of its packages to their flakes), and is deployed there before the
pull request that needs it, which CI builds with the caches bastion already trusts; trusting one on the workstations
alone buys nothing, since CI builds their closures on bastion, which serves them from niks3 first.

**Apps** — every operator task is a flake app built with `writeShellApplication`; switch to
`writers.writePython3Bin` past ~100 lines or when it parses data. Only workflow YAML and `.envrc`
stay outside Nix.

**Checks** — a check that needs a host's `pkgs` sits under `flake.checks.${fleet.hosts.HOST.system}`;
one that needs only tools stays in `perSystem`. A check made for every NixOS host that runs a
service goes through [_host-checks.nix](../../../modules/nix/_host-checks.nix) (name, enabled predicate, derivation). Prefer `runCommand` assertions on generated config
over `nixosTest`; the VM tests, `storage` and `storage-perlless` (the edge's) in [storage.nix](../../../modules/hosts/storage.nix) and `deploy-sudo` in [deploy.nix](../../../modules/operating/deploy.nix), need KVM, which bastion's Nix daemon detects from `/dev/kvm` and [builder.nix](../../../modules/operating/builder.nix) advertises to the hosts that build there. The `apps` check builds
every flake app, which is what runs shellcheck on them. `format` runs treefmt over a copy of the tree ([dev-shell.nix](../../../modules/nix/dev-shell.nix)) and fails on unformatted Nix, OpenTofu, Luau, shell, TOML, JSON or YAML, leaving out `secrets/`, and on a workflow that actionlint (its shell through shellcheck) or zizmor, offline, rejects; their exceptions are in [actionlint.yaml](../../../.forgejo/actionlint.yaml) and [zizmor.yml](../../../.forgejo/zizmor.yml), which also turns off `excessive-permissions` (Forgejo ignores `permissions` and warns on it) and exempts `review.yml` from `dangerous-triggers`, since it reads the pull request only as data. `links` fails on a relative Markdown link whose target is missing, or whose `#anchor` names no heading in a Markdown target; its slugs are ASCII and carry no `-1` suffix for a repeated heading, so link to the first of a repeated or non-ASCII heading.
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

## Pins

Every input is a table in [pins.toml](../../../.tack/pins.toml), whose keys
[tack's reference](https://docs.manic.systems/tack) documents. Add one with
`nix run .#tack -- add NAME URL`, or write its table and run `nix run .#tack -- update NAME`;
then `git add .tack`, since the flake reads only tracked files. A new pin lists the transitive
inputs it never uses in `omit_inputs`, and goes in the group of what uses it (`[inputs.GROUP.NAME]`). A group is
only for tack: Nix still reads `inputs.NAME`, `[groups.GROUP]` holds the keys its pins share, and naming a group in an
update also moves its frozen pins, so name single pins where only some are frozen.

- Type: a source tree the fleet fetches from a Git forge is a `type = "fetch"` pin, left at the
  default `fetch_mode`, whose eval fetch gives the same store path as `fetchFromGitHub`; a package
  built from it is a `pkgs/NAME.nix` that takes `src` from `inputs`. A release file is a
  `type = "fixed"` pin with a `tag` template, read as `inputs.NAME`, its version from
  `pins.lock.json`. Only what a pin cannot lock is left to nix-update: a build with its own
  dependency hash (Caddy with its plugins, invidious-companion, JobOps, MinusPod's web UI). Nothing moves
  the Minecraft pack, game and loader versions in kid-desktop.nix, which says so with a `shortcut:`. A pin the fleet reads only from `pins.lock.json` (a
  commit or version), never as a tree, or a large tree read only at build time, takes `fetch_mode = "build"`, so
  neither evaluation nor CI's `pinSources` step downloads it (`crowdsec-hub`, `minuspod`, `job-ops`, `yolov9`, the `wallpapers`
  group).
- Movement: a pin with a `tag` template follows upstream's newest matching release tag, any other
  its branch head; a pin whose upstream has no usable tags carries a `shortcut:` above its table.
  `frozen` or a `?rev=` in the URL holds a pin. The `wallpapers` group is frozen so a favourite's file never
  vanishes; `nix run .#tack -- update wallpapers` moves it once the list is checked. The `grafana` group (the dashboards) and the
  `minecraft` group (the mods added to the pack, held to its Minecraft version by their `tag` and `tags_from`) are frozen too, and move the same way,
  as are `camoufox` ([jobops](../services/jobops.md)), Frigate's `yolov9` and `yolov9-s` ([frigate](../services/frigate.md)), the `voice` group (Home Assistant's speech model and voice, which upstream does not tag by version, so a better one is a new URL; the two `piper-voice` pins move together)
  and the `home-assistant` group (the tablet's voice satellite: `linux-voice-assistant`, `pymicro-features` and `pymicro-wakeword`), which runs on surface as `kiosk` with the
  microphone and the dashboard's Home Assistant session: read its diff before moving it, and `pymicro-wakeword`'s release carries a prebuilt library no diff shows. The
  `noctalia-plugins`, `noctalia-templates`, `easynews-indexer` and `zen-theme-store` pins have no tags to follow and their code runs beside
  credentials or in the browser, so each is frozen, as are `dorian`, which is finished, and `nix-minecraft`, whose fetcher the pack's `packHash` depends on: `nix run .#tack -- look -v NAME` lists what upstream added, to read before
  `nix run .#tack -- update NAME`. The Paseo and Umbriel pins are frozen, and
  each module asserts its pin's minor release matches its package's (agents.nix against llm-agents',
  umbriel.nix against nixpkgs'): once that package moves to a new minor, `nix run .#tack -- update NAME` moves that pin to
  upstream's newest tag, which must be that minor. Until it does, the assertion fails the evaluation of
  the update pull request that moved the package, so that run goes into the same pull request.
- `nix run .#tack -- look -v` shows what an update would move, commit by commit;
  `nix run .#tack -- undo` reverts tack's last change to `.tack`.
- Never hand-edit `pins.lock.json`: the resolver fetches a locked input by `narHash`, so a revision
  bump without its hash keeps the old tree where cached and fails elsewhere;
  `nix run .#tack -- update NAME` instead. Each pin keeps its own version literal so only that line
  is rewritten.
- When a locked URL or revision serves different content than its lock records (a re-uploaded
  release file), `tack update` fails on it as drift. Find out why upstream changed
  it before `nix run .#tack -- update NAME --accept`.

## Package updates

The daily vulnix report and its whitelist are [vulnerabilities.nix](../../../modules/nix/vulnerabilities.nix); the
[README's CI section](../../../README.md#ci) says how a run fails and how an entry is judged.

`nix run .#update` ([pins.nix](../../../modules/nix/pins.nix)) is the only updater: it runs `tack update`, which moves every pin that is not held ([Pins](#pins)) (on a host with the
GitHub token, tack authenticates with it: [secrets](../operating/secrets.md)), then, in a fresh evaluation that reads the moved pins, the `update-pins` app. nix-update bumps `pkgs/caddy.nix` with its
hashes, against bastion's nixpkgs, which builds Caddy for it and edge, and [update-pins.sh](../../../assets/update-pins.sh) bumps what nix-update cannot see
(Caddy plugin versions, tack's resolver after a tack bump, each OpenTofu
provider's constraint and lock). The `update` workflow runs its two steps daily as two steps of its own, so only tack's holds a GitHub token, and opens the result as a pull request ([services: forgejo](../services/forgejo.md)); a step added to the app goes into the workflow too. The operator reads the
diff before merging, above all `pins.lock.json` and plugin moves: the inputs on every host, the Claude Code plugins as `marcos` in the agent guest, `llm-agents`, which follows its branch and
supplies the Claude Code that runs in that guest, in Hermes and in the review job with its tokens, Hermes itself, and the Paseo daemon
that runs that guest's agents and the workstations' Paseo app, and the Paseo plugins
`paseo-kit`, which follows its branch, and `better-paseo`, which follows its release tags, in that guest's daemon with
every credential it holds ([guests: agents](../guests/agents.md)), and `py-cord`, which
follows its releases and runs in Dorian on bastion with the Discord token, and `invidious-companion`, which follows its branch with no credential but the key it shares with Invidious, and `job-ops`, which follows its release tags with its Anthropic API key, each unit
sandboxed by [_sandboxed-service.nix](../../../modules/services/_sandboxed-service.nix), and `minuspod`, which follows its release tags with its own Anthropic API key in the sandbox of nixpkgs' module, and the `blackboard-sync` group, whose five pins follow their release tags and run unsandboxed as `marcos` on the workstations, beside the college session;
a provider move needs a `tofu plan` with no changes. Updates take the newest release
at once, with no release-age cool-down: that read is the only gate.

## Refactor check

A refactor must not change what the hosts build. Run this at the base and on the branch; the two
outputs must be identical:

```sh
nix eval --json .#nixosConfigurations --apply 'builtins.mapAttrs (_: h: h.config.system.build.toplevel.outPath)'
```

Write the output outside the checkout.
