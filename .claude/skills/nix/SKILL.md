---
name: nix
description: "How this flake is organized (dendritic flake-parts + import-tree): where a module, host fact, fleet.* option, package pin, app, check or test goes, Nix merge and argument rules, package updates and the vulnix vulnerabilities report, and output-preserving refactors. Use before changing or adding any Nix, and when asking where something belongs."
---

# Nix

- `flake.nix` holds only `flake-parts.lib.mkFlake` over `import-tree ./modules`. Its inputs are
  [tack](https://docs.manic.systems/tack) pins ([Pins](#pins)).
- Every file under `modules/` is a flake-parts module for one concern. The only Nix elsewhere is
  the package expressions in `pkgs/` and tack's generated resolver, `.tack/default.nix`, which the
  `tack-resolver` check in [pins.nix](../../../modules/nix/pins.nix) holds to nixpkgs' `tack`.
- [flake-parts.nix](../../../modules/nix/flake-parts.nix) lists the systems and loads the flake
  module that makes `flake.modules.*` exist. [base.nix](../../../modules/nix/base.nix) is what a
  host gets before any role; [minimal.nix](../../../modules/nix/minimal.nix), which `base` and both
  MicroVM guests import, takes away what no machine here needs from NixOS's defaults, such as the setuid helpers.

Background: [dendritic pattern](https://github.com/mightyiam/dendritic),
[module semantics](https://nixos.org/manual/nixos/stable/#sec-writing-modules).

## Placement

| Contribution | Owner |
|---|---|
| Every host / role / service | `flake.modules.nixos.base` / `server`, `desktop` / `flake.modules.nixos.SERVICE` |
| Operator user settings | `flake.modules.homeManager.base` (the shell and its completion, an editor, Rex) on every host `marcos` logs in to (`operator-login`) and the agents guest; `homeManager.tools` (Starship and the everyday command-line tools) on the `desktop` role, through `dev`, and the agents guest; `homeManager.dev` (Git, editors, dev tools) on the `desktop` role; `homeManager.desktop` for the Linux desktop |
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

- State and logs: which paths it writes, which go under `/persist` and with what owner and mode,
  and which are deliberately lost on reboot.
  - A `DynamicUser` unit's directory is kept with
    [_private-state.nix](../../../modules/hosts/_private-state.nix). Its owner applies only when it
    is created, because a deploy that changes any tmpfiles rule reapplies them all under the
    running units.
  - A user that owns data on a pool gets a pinned uid and gid, since a reinstall reallocates
    dynamic ids.
- Dependencies: what it needs at boot and at runtime (network, DNS, tailnet, another host, a
  secret), ordered with `after`/`wants`, and what happens when each is down. No single upstream
  for anything a certificate or a deploy needs.
- Secrets: how each reaches the unit (`LoadCredential`, `*File`, environment file), that it
  restarts the reader, and where it could leak (logs, query strings, argv, store).
- Reloads: how the upstream NixOS module applies a config change (reload or restart) and that
  nothing in the config disables it.
- Exposure: ports opened, on which interface, and what admits or denies traffic.
  - A `fleet.web.apps` entry on `127.0.0.1` is guarded to Caddy and its `localClients`
    ([caddy.nix](../../../modules/proxy/caddy.nix)). Name every other local account that calls it,
    the app's own included when its unit probes itself, giving a dynamic one a fixed uid.
  - Any other local port that answers without authentication gets a `fleet.loopbackGuards` entry
    ([loopback-guards.nix](../../../modules/proxy/loopback-guards.nix)).

## Nix rules

### Arguments

- Request only what you use; inner modules take their own `lib` and `pkgs`.
- Every host, its MicroVMs and Home Manager follow the one `nixpkgs` pin, on unstable
  ([fleet.nix](../../../modules/nix/fleet.nix)). `[all_follow]` in
  [pins.toml](../../../.tack/pins.toml) points every pin's `nixpkgs` at it, except a pin with
  `exclude_follow = ["nixpkgs"]`.
- No overlays unless nixpkgs forces one, no `inputs.self` pass-through, no mixed package sets.
- `with` only for capability imports.
- Read `inputs`: flake-parts' `inputs'` and `self.inputs` are empty, since the flake declares none.

### Merging

- No Nix `//` in code we write. A `//` inside a string for jq, a shell or sed is not Nix.
- Config shared between classes or hosts is a module both import. A value built from several parts
  is `lib.mkMerge [ … ]` or `lib.listToAttrs`.
- `mkDefault` for policy a host may override. A non-obvious `mkForce` gets one sentence in the
  owning skill naming the attribute.
- Extend an upstream default list at its priority: `mkDefault (mkAfter …)`.

### Language and options

- No `rec`; `inherit` over repetition. No `if` around whole attrsets: `mkIf`, `lib.optional`,
  `lib.optionals` or `lib.optionalString`.
- A value computed from another option reads `config`, never a copy.
- A store path comes from interpolating a derivation, never a literal `/nix/store` path. No
  `builtins.currentSystem`, `--impure`, `getEnv` or import-from-derivation in anything a check or
  app evaluates.
- Every declared option has a type and a description, camelCase except when it names a package
  attribute; `enum` and `submodule` over `attrs`, `anything` or `raw`. No `mkEnableOption`.
- `lib.getExe`, relative paths, and `enableStrictShellChecks` on units whose scripts are this
  repository's. Comments follow [CLAUDE.md](../../../CLAUDE.md).

### Where a package comes from

1. **nixpkgs ships it:** use nixpkgs, for cache.nixos.org's build, even when the upstream flake is
   ahead. A pin then supplies only what nixpkgs lacks, usually the module (Umbriel, Luciole,
   niks3). The exceptions are `vulnix` ([vulnerabilities.nix](../../../modules/nix/vulnerabilities.nix))
   and `lazymc` ([minecraft.nix](../../../modules/services/minecraft.nix)), whose pins replace the source of
   nixpkgs' package, and `offprism` ([minecraft.nix](../../../modules/desktop/minecraft.nix)), a fork built with nixpkgs'
   Prism Launcher expression.
2. **It is a coding agent:** Claude Code, its ACP adapter and Hermes
   come from `llm-agents`, which nixpkgs trails by days on a model release. Paseo comes whole
   from its own flake, the `paseo` pin; `hermes-agent` supplies Hermes's module and plugin catalog.
3. **nixpkgs lacks it:** use a pin built against our nixpkgs. The exceptions are a build too large
   to repeat (Zed), a flake upstream says is not for consumers (Tailscale), and a pin that keeps
   its own nixpkgs with `exclude_follow`, for its upstream's cache or because it breaks against
   ours; its `shortcut:` says which.

### Binary caches

- Substituters go in `nix.settings`, never flake `nixConfig`.
- Only bastion, the builder, trusts upstreams' caches
  ([builder.nix](../../../modules/operating/builder.nix)). The other hosts get those paths through
  niks3 (`niks3-cache` in [niks3.nix](../../../modules/services/niks3.nix)), so trusting a cache on
  a workstation buys nothing. Edge builds only nixpkgs and needs none of them.
- A trusted key signs any path, not only its project's, so a cache earns trust only by saving a
  build bastion would repeat. Noctalia's is the operator's exception, kept for a move of its
  packages to their flakes.
- Deploy a new cache to bastion before the pull request that needs it, since CI builds there.
- A cache on the tailnet is often asleep, so [base.nix](../../../modules/nix/base.nix) gives up on
  one early and falls back. Its `download-attempts` applies to every download, not only
  substituters.

### Apps

Every operator task is a flake app built with `writeShellApplication`; switch to
`writers.writePython3Bin` past ~100 lines or when it parses data. Only workflow YAML and `.envrc`
stay outside Nix.

### Checks

- A check that needs a host's `pkgs` sits under `flake.checks.${fleet.hosts.HOST.system}`; one that
  needs only tools stays in `perSystem`. One made for every NixOS host that runs a service goes
  through [_host-checks.nix](../../../modules/nix/_host-checks.nix).
- Prefer `runCommand` assertions on generated config over `nixosTest`. The VM tests, in
  [storage.nix](../../../modules/hosts/storage.nix) and
  [deploy.nix](../../../modules/operating/deploy.nix), need KVM, which bastion's builder has.
- Assertions guard independently contributed policy, never a value against the expression that
  produced it.
- The tree-wide checks are in [dev-shell.nix](../../../modules/nix/dev-shell.nix):
  - `apps` builds every flake app, which is what runs shellcheck on them.
  - `format` runs treefmt over everything but `secrets/`, with actionlint and zizmor on the
    workflows; exceptions go in [actionlint.yaml](../../../.forgejo/actionlint.yaml) and
    [zizmor.yml](../../../.forgejo/zizmor.yml), where `excessive-permissions` is off because Forgejo
    ignores `permissions` and warns on it.
  - `links` fails on a relative Markdown link or `#anchor` with no target. Its slugs are ASCII with
    no `-1` suffix, so link to the first of a repeated or non-ASCII heading.
- A package that filters a source into the store while it is evaluated cannot be evaluated
  read-only, so [check.yml](../../../.forgejo/workflows/check.yml) and the README's check commands
  evaluate every host's system once before `nix flake check --no-build`.
- What CI builds when: [README](../../../README.md#ci).

## Pins

Every input is a table in [pins.toml](../../../.tack/pins.toml), locked in `.tack/pins.lock.json`;
[tack's reference](https://docs.manic.systems/tack) documents the keys.

| To | Run |
|---|---|
| Add a pin | `nix run .#tack -- add NAME URL`, or write its table and update it |
| Move one | `nix run .#tack -- update NAME` |
| See what an update would move, commit by commit | `nix run .#tack -- look -v [NAME]` |
| Revert tack's last change | `nix run .#tack -- undo` |

- Run `git add .tack` after any of them: the flake reads only tracked files.
- Never hand-edit `pins.lock.json`. The resolver fetches by `narHash`, so a revision bumped without
  its hash keeps the old tree where cached and fails elsewhere.
- `tack update` fails as drift when a locked URL or revision serves different content (a
  re-uploaded release file). Find out why before `nix run .#tack -- update NAME --accept`.

### Writing one

- A pin goes in the group of what uses it (`[inputs.GROUP.NAME]`), but Nix still reads
  `inputs.NAME`. `[groups.GROUP]` holds the keys its pins share.
- List the transitive inputs it never uses in `omit_inputs`.
- A source tree from a Git forge is `type = "fetch"` with the default `fetch_mode`, which gives the
  same store path as `fetchFromGitHub`. A package built from it is a `pkgs/NAME.nix` that takes
  `src` from `inputs`.
- A release file is `type = "fixed"` with a `tag` template; its version is read from
  `pins.lock.json`.
- `fetch_mode = "build"` is for a pin read only from `pins.lock.json`, never as a tree, and for a
  large tree read only at build time. Neither evaluation nor CI's `pinSources` step then
  downloads it.
- What a pin cannot lock is left to nix-update: a build with its own dependency hash
  ([Package updates](#package-updates)). Nothing moves the Minecraft pack, game and loader versions
  in [_minecraft.nix](../../../modules/desktop/_minecraft.nix), as its `shortcut:` says.

### What moves a pin

A pin with a `tag` template follows upstream's newest matching release, any other its branch head.
One whose upstream has no usable tags carries a `shortcut:` above its table, except `dorian`, which
will get none. `frozen` holds a pin until an update names it, and a `?rev=` in the URL until the URL
is edited. Naming a group moves its frozen pins too, so name single pins where only some are frozen.

Before moving a frozen pin, read `look -v` and the reason it is held:

| Frozen | Why, and what to check |
|---|---|
| `umbriel` | The pin's minor release must match its package's in nixpkgs, which umbriel.nix asserts. When the package moves to a new minor, the update pull request fails evaluation until the pin is updated in that same pull request. |
| `noctalia-plugins`, `noctalia-templates`, `easynews-indexer`, `zen-theme-store` | No tags, and the code runs beside credentials or in the browser: read the diff. |
| `shelltint` | The helper and the extension must be the same version, and both see every page: read the diff, and set the add-on site's file id of that version in [shelltint.nix](../../../modules/desktop/shelltint.nix). |
| `paseo-kit` | No tags, and the code runs beside the agents guest's credentials: read the diff, and check that `plugins/host-monitor` still holds a `paseo-plugin.json`, since no check does. |
| `home-assistant` group | The tablet's voice satellite runs on surface as `kiosk`, with the microphone and the dashboard's Home Assistant session: read the diff. `pymicro-wakeword`'s release carries a prebuilt library no diff shows. `blink-instant-events` runs inside Home Assistant and holds the Blink account's tokens: read the diff. `parcels` runs there too and reads the delivery mailbox: read the diff, and hold a commit until its tags catch up with its manifest. `pipup` runs there too and can install apps on a TV that allows its ADB key: read the diff. |
| `voice` group | Upstream does not tag by version, so a better model or voice is a new URL. The two `piper-voice` pins move together. |
| `minecraft` group | The mods match the pack's Minecraft version, through `tag` and `tags_from`. |
| `nix-minecraft` | The pack's `packHash` depends on its fetcher, and bastion runs its module and Fabric server. |
| `wallpapers` group | A favourite's file must not vanish: check the list. |
| `lazymc` | A commit past the last release, whose `cargoHash` [minecraft.nix](../../../modules/services/minecraft.nix) sets: see its `shortcut:`. |
| `dorian` | The bot is finished upstream and runs with the Discord token: read the diff. |
| `grafana` group | Dashboards are downloaded files, not Git trees: compare the JSON and check the panels after the deploy. |
| `vulnix`, `camoufox`, `yolov9`, `yolov9-s` | See its `shortcut:` in pins.toml, [jobops](../services/jobops.md) and [frigate](../services/frigate.md). |

## Package updates

`nix run .#update` ([pins.nix](../../../modules/nix/pins.nix)) is the only updater. It runs two
steps:

1. `tack update` moves every pin that is not held. On a host with the GitHub token, tack
   authenticates with it ([secrets](../operating/secrets.md)).
2. `update-pins`, in a fresh evaluation that reads the moved pins, runs nix-update on Caddy and on
   the dependency hashes of invidious-companion, JobOps and MinusPod's web UI. Its
   [update-pins.sh](../../../assets/update-pins.sh) also moves Caddy's plugins, tack's resolver
   and the OpenTofu providers.

The daily `update` workflow runs them as separate steps, so only tack's holds a GitHub token, and
opens the result as a pull request ([forgejo](../services/forgejo.md)). A step added to the app
goes into the workflow too.

Updates take the newest release at once, with no cool-down: the operator reading the diff before
merging is the only gate. Read every move in `pins.lock.json`, since most pins run code on some
host, `nixpkgs` on all of them. This table is not the full list, only the ones to read first,
because their code runs beside credentials:

| Pin | Runs |
|---|---|
| `llm-agents` | Claude Code in the agents guest, in Hermes and in the review job with its tokens; Hermes itself |
| `claude-plugins-official`, `ponytail`, `typesafe-skills` | as `marcos` in the agents guest |
| `paseo` | the guest's Paseo daemon, with every credential it holds ([agents](../guests/agents.md)), and its NixOS module |
| `paseo-kit`, `better-paseo` | in the guest's Paseo daemon, with the same credentials ([agents](../guests/agents.md)) |
| `hermes-agent` | Hermes's NixOS module in the hermes guest |
| `camofox-browser` | sandboxed in the hermes guest as its own user, opening any page the main agent or the jobs bot asks for ([hermes](../guests/hermes.md#camoufox)) |
| `hermes-baikal`, `mealie-mcp`, `walmart-ca-mcp`, `instacart-ca-mcp` | in the hermes guest: the first beside every token the gateway holds, the second with Mealie's, the last two as the gateway's user, each driving a browser ([hermes](../guests/hermes.md), which also says to check their tools against `approvals.tools`, or the price servers' against `tools.include`) |
| `job-ops`, `minuspod` | sandboxed on bastion, each with its own Anthropic API key |
| `py-cord` | sandboxed on bastion in Dorian, with the Discord token |
| `invidious-companion` | sandboxed on bastion, with only the key it shares with Invidious |
| `offprism` | unsandboxed as `marcos` and `ian` on the gaming hosts and inspiron, holding their Microsoft sign-ins |
| `handset` | unsandboxed as `marcos` on the workstation that takes calls, with the phone's calls, contacts and call history |
| `shelltint` | as `marcos` on the workstations, its extension reading every page in Zen; only its compiler is sandboxed, since the styles it downloads can run code in it ([shelltint.nix](../../../pkgs/shelltint.nix)) |
| `blackboard-sync` group | unsandboxed as `marcos` on the workstations, beside the college session |

The sandbox is [_sandboxed-service.nix](../../../modules/services/_sandboxed-service.nix), or
nixpkgs' module for MinusPod. An OpenTofu provider move needs a `tofu plan` with no changes.

The daily vulnix report and its whitelist are
[vulnerabilities.nix](../../../modules/nix/vulnerabilities.nix); the
[README's CI section](../../../README.md#ci) says how a run fails and how an entry is judged.

## Refactor check

A refactor must not change what the hosts build. Run this at the base and on the branch; the two
outputs must be identical:

```sh
nix eval --json .#nixosConfigurations --apply 'builtins.mapAttrs (_: h: h.config.system.build.toplevel.outPath)'
```

Write the output outside the checkout.
