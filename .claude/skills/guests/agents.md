# Agents

[agents.nix](../../../modules/agents.nix) runs one guest, `agents`, as `microvm@agents` on
bastion ([microvm.nix](https://microvm-nix.github.io/microvm.nix/) host module, cloud-hypervisor).
The guest is the boundary for unattended agents: its own kernel, no fleet secret, no route to
the LANs or the tailnet's hosts. It is not a `fleet.hosts` entry: it builds inside bastion's
closure. A bastion deploy installs the guest's new system but does not restart it, since a nixpkgs
or plugin bump would end every session in it on each update; `agents-restart` in agents.nix names
what does restart it, and anything else reaches the guest at its next restart. `microvm@agents`
requires `install-microvm-agents`: upstream only orders the
two, so a restart could boot the guest into the previous system before the link moved.

cloud-hypervisor, not QEMU: the QEMU runner opens its disks with io_uring, which
[server.nix](../../../modules/server.nix) disables. It cannot pass systemd credentials, so the
secrets the guest gets come over a read-only virtiofs share. `microvm.vsock.cid` stays unset,
at the cost of an evaluation warning, so the guest has no channel to the host's systemd.
Activation runs no Perl: `/etc` is an overlay and userborn makes the accounts, as on the hosts,
but from an empty directory instead of the Perl activation's `uid-map`: that map still held `agent`,
a former name of `marcos`, on uid 1000, and userborn skips a pinned account whose id is taken.
It does not boot through nixos-init, which refuses the `postBootCommands` microvm.nix loads the
store's database with.

## Disks

The guest's Nix store is a read-only image built with bastion, under a writable overlay, so
`nix build` works inside. `/var/lib/microvms` is the dataset `apps/agents`
([data.nix](../../../modules/hosts/bastion/data.nix)), neither snapshotted nor backed up: work
that matters is pushed. Three images live there: `store.img` (the overlay, deleted before every
start because the guest's Nix database starts empty), `state.img` (`/var/lib`: the tailnet node, the accounts userborn makes under `/var/lib/accounts`,
the SSH host key) and `home.img` (`/home`). The root is memory and is lost on restart; builds write their temporary files to the store overlay's disk instead, are capped in CPU and memory and are the OOM killer's first choice, so a large build fails rather than the agents ([agents.nix](../../../modules/agents.nix)). Evaluating
the whole flake (the README's check commands) fits in the guest's memory only while no build runs and few agent sessions are busy, and never several evaluations at once; a large build may not, so where the whole check cannot run here,
[CLAUDE.md](../../../CLAUDE.md#method) says what to run instead.

`home.img` outlives every restart, and everything in it is the agent's to write: Claude Code's
memory, Paseo's schedules, shell startup files, Git hooks, programs under `~/.local/bin` or in a
checkout. A session steered by something it read can leave any of those behind for the sessions
after it, and nothing in the guest tells a planted one from a kept one. The reset is deleting `home.img` with the guest
stopped: the next start makes an empty one, as it does for `store.img`. The checkouts, Paseo's
state, the memory and the Cursor and pi sign-ins go with it; the tailnet login and the SSH host
key, in `state.img`, stay.

Home Manager makes its links again at every restart (pi's settings, skill and `mcp.json`, Cursor's `mcp.json` and
ponytail skills). A file an agent left in one's way is moved aside as `.backup`, so an edit of one lasts
until then; a link left in the way fails that activation, as it would on a workstation.

## Network

The guest's tap carries a /24 that only
bastion and the guest sit on. The `agents` nftables table drops everything the guest sends to
bastion itself, to any private, CGNAT, link-local or multicast address, to the tailnet interface
and over IPv6, and new connections forwarded towards it, and masquerades the rest to the
internet. The guest resolves through the tailnet's public resolvers. It keeps its journal off the console (`services.journald.settings.Journal.ForwardToConsole` is
off), so nothing a process in it logs lands in bastion's journal. `microvm@agents` requires
`nftables.service`, so the guest does not run without the ruleset: a firewall that fails to load
keeps it down, and one that is stopped or restarted takes it along. A switch reloads the ruleset
and leaves the guest alone.

The guest joins the tailnet as `tag:agent`
([main.tf](../../../opentofu/tailscale/main.tf)): admin clients reach its port 22 and the Paseo port, and the tag's one
grant is bastion's port 443, for Grafana, the forge and SearXNG: the guest resolves `grafana.DOMAIN`,
`git.DOMAIN` and `search.DOMAIN` to bastion's tailnet address through its hosts file. That port is the LAN proxy, which routes by host name,
so the guest reaches the sign-in page of every app it serves; each app's own login is the gate,
except ntfy's `alerts` topic, which needs none ([services: monitoring](../services/monitoring.md)),
and the tailnet policy's tests keep the cache, the state database and bastion's DNS out. The
guest is to leave that port: the LAN proxy also listens on `fleet.agentsGrafanaPort`, where it
serves `grafana.DOMAIN` and aborts every other name, the tag is granted that port too, and
bastion's firewall admits it on the tailnet interface alone. Its key is `agents/tailscale-auth-key` in `secrets/hosts/bastion.yaml`,
moved from the `enrollment_keys` output like a host's ([operating: tailnet](../operating/tailnet.md)) and
read once, when `state.img` holds no login, so a refreshed key does not restart the guest.

Two limits of filtering by destination address:

- The home gateway's own WAN address is public, so the guest reaches the gateway there,
  masqueraded as bastion: its DNS, NTP and the sign-in page of its HTTPS interface, which the
  LAN firewall ([opentofu skill](../opentofu/SKILL.md)) admits from bastion for the tailnet's
  admin clients. Accepted: the guest holds no gateway credential.
- A tailnet peer on a home LAN cannot reach the guest directly, so its SSH and Paseo sessions go
  through a relay.

## Access

`ssh marcos@agents` with the operator's login key; `marcos` has no sudo and the guest has no root
login, so a change to the guest is a change to agents.nix. Agent sessions run under Paseo (below).
The guest lingers `marcos` and runs `marcos`'s Rex server, started at boot beside the Rex login server
([rex.nix](../../../modules/rex.nix)), so a Rex client adds it as a machine over that SSH and its terminals, which see every credential
the guest holds, outlive the connection. Zed opens it as a remote project over the same SSH: `~/.zed_server` links the
remote server of nixpkgs' Zed, the build the desktops run, so client and server versions match and Zed downloads nothing;
the guest carries the server alone, not the editor. A Zed on the desktops ahead of or behind it finds no matching server.
Zed's agent panel in that project runs the agents the guest's own `~/.config/zed/settings.json` declares (Claude Code,
Codex, Pi and Cursor over ACP, in agents.nix), started by the remote server in the guest with the shell's exported tokens;
MiniMax, Z.ai and Kimi are models of the Pi agent. Lingering also starts `marcos`'s user manager at every
boot, so a user unit an agent enables in `~/.config/systemd/user` on `home.img` runs then, with
those credentials and no session open; that is accepted beside what agents can already write
that runs again, such as hooks in the mutable `~/.claude/settings.json`. Look there first when
the guest does something nobody started.

## Claude

`nixos.claude-agent` in [claude.nix](../../../modules/claude.nix) gives the guest's Claude Code
its plugins, MCP servers and model as managed settings and one generated plugin, so none of that
depends on the agent's home. The MCP servers, the same for Claude Code, pi and Cursor, are in [_mcp.nix](../../../modules/_mcp.nix). The Grafana one is read-only, on `agents/grafana-token`, a
Viewer service account's token; [hermes.md](hermes.md) shares it, and SparkyFitness is Hermes's alone. The nixos, SearXNG and OpenTofu registry servers need no credential; SearXNG is bastion's ([services: searxng](../services/searxng.md)).
The forge goes through `tea`, whose one login, `forge`, the `tea-login` unit writes at boot from `agents/forgejo-token` to
`/run/tea-login/config.yml`, a tmpfs that `~/.config/tea/config.yml` links to, so the token never reaches the store or `home.img`.
Paseo recognizes the forge, and offers its pull requests in the changes tab, only through such a login in `tea login list`:
it makes no anonymous requests, and a token passed in the environment does not count. Git over HTTPS goes through a
credential helper that reads the same token as the user `agents`. The guest has no Bash
sandbox: the guest itself is the boundary. The account's connectors stay out.

## Paseo and the other agents

Claude Code and pi run under ponytail ([ponytail](https://github.com/DietrichGebert/ponytail), the `ponytail` pin,
which has a tag template): Claude Code as a plugin, pi as a package in its settings, both loaded from the pin's store path.
The level is `~/.config/ponytail/config.json`, a link the Home Manager module in [ponytail.nix](../../../modules/ponytail.nix) makes and the one place both read it. `/ponytail lite`,
`full`, `ultra` or `off` changes it for the session in either; `/ponytail default LEVEL` cannot save it through the read-only
link, and a file an agent puts in its place is replaced at the next activation. `claude-agent` asserts that some Home Manager user
declares it. pi's package brings ponytail's six skills too. The Cursor CLI gets those six skills alone, each of the
pin's skill directories linked under `~/.cursor/skills/`, so ponytail runs there only when `/ponytail` invokes it or the agent
picks the skill for a coding task, at the skill's own default level, not the one in `config.json`.

The Cursor CLI (`cursor-agent`), pi and Codex sit beside Claude Code; no other coding agent is installed.
Codex runs in Zed, through `codex-acp`, and in Paseo, as its built-in `codex` provider, both on the one `codex login`. It gets none of the others' MCP
servers, ponytail or rtk: its `mcp_servers` set `env` as written and forward variables only through `env_vars`, so `_mcp.nix`'s `${VAR}` entries would need translating first.
They, rtk, Paseo's daemon and its desktop app are nixpkgs' packages; Paseo's module comes from the
`paseo` pin ([nix skill](../nix/SKILL.md)). pi's configuration is [pi.nix](../../../modules/pi.nix) and Cursor's
[cursor.nix](../../../modules/cursor.nix), which give both the same MCP servers as Claude Code's plugin: pi in its config
directory, Cursor in `~/.cursor/mcp.json`. Its self-update (`cursor-agent update`) cannot replace a store path; a nixpkgs update moves it. An update that offers the switch to
Grok Build leaves `~/.cursor/grok-switch.json` pending, and every later start warns that it cannot undo the switch; deleting
that file ends the warning.
Paseo runs it over ACP as the custom provider `cursor` in agents.nix (the id for which Paseo uses its own Cursor client;
Cursor is not one of its built-in providers), and Zed as its `Cursor` agent, both as `cursor-agent acp --trust`: an ACP
session cannot answer Cursor's workspace-trust prompt, so without the flag every session in an untrusted folder fails.
The flag trusts every folder they open, but commands still go through Cursor's approval, unlike `--force`/`--yolo`, which
skip it, and a project's own `.cursor/mcp.json` server still waits for approval (`cursor-agent mcp list` shows it as
`needs approval`). Its rules and the skills above load from any folder it opens. No hook runs in its ACP sessions: neither a
project's nor the user's `.cursor/hooks.json` fired on session, prompt or tool events, so `--trust` adds none. Its hook
loader reads a project's `.cursor/hooks.json` and `.claude/settings.json` whatever the folder's trust, so if a later
version runs hooks over ACP, a repository an agent opens runs its hooks with the guest's credentials; test that on a bump. So what a pi or Cursor session reads
from Grafana, logs with host names, addresses, user names and request paths included, goes to the provider of
the model it runs on. pi reads the skills through `.agents/skills` once `/trust` is given. Cursor also reads skills from
`.claude/skills`, `.agents/skills` and Claude Code's plugins, so what an agent leaves there runs in Cursor too.
TypeSafe's skill for writing code that calls its Jev API, from the `typesafe-skills`
pin, reaches Claude Code through the generated plugin (`/hm:typesafe-ai`) and pi through its own skills directory; Cursor
gets none. Only the
skill's directory is copied, never the repository's plugin manifest, so an upstream commit cannot add
hooks, commands or MCP servers. The pin follows release tags; its moves are
instructions those two agents follow, part of the update read.

The fleet ships jaq instead of jq ([home.nix](../../../modules/home.nix)), and the guest puts it on the
PATH as both `jaq` and `jq`, so an agent that reaches for `jq` gets jaq, which rejects some jq filters
and gives different results for a few others ([jaq's README](https://github.com/01mf02/jaq)).
Python 3 (nixpkgs' `python3`, no extra modules) is on the PATH for the scripts agents write and run.

The [Paseo](https://paseo.sh) daemon (`services.paseo` in agents.nix) runs any of them for its desktop,
web and mobile clients, as `marcos` with the same tokens a shell gets. It listens on
`fleet.paseoPort`, which the guest's firewall opens on the tailnet interface only and the tailnet
policy grants to admin clients alone ([opentofu skill](../opentofu/SKILL.md)), and asks every
client for `agents/paseo-password`, which may not hold a single quote; without it the daemon does
not start. The phone app connects to `agents` on that port, and a browser on an admin device opens the web UI
the daemon serves there (`features.webUi`), `http://agents:6767` (only that short name: the daemon refuses the full tailnet name), and the desktop app connects as a Remote SSH host `ssh://marcos@agents`. The declared settings drop Paseo's default `https://app.paseo.sh`
origin, so a web page elsewhere cannot drive it, and keep the browser tools off, since their tabs
live in Paseo's desktop app and would browse from the workstation, outside the guest. They also inject
Paseo's MCP server into every agent, so any session can start, prompt and stop other agents and
create schedules. The unit writes those settings over `~/.paseo/config.json` at every start, so a
setting changed in an app lasts until the next restart. Plugins follow it: one installed from an app or with `paseo plugin install` is gone after the next
restart, so a plugin is a `plugins.ID` directory source in those settings, with `pluginsEnabled`.
[Host monitor](https://paseo.sh/plugins/a31521424/host-monitor) (the guest's CPU, memory, disk and
network in the sidebar footer, read from `/proc` and `statfs`) needs no build, so its source is
the `type = "fetch"` pin `paseo-kit` (`plugins/host-monitor`). `paseo-kit` has no tags, so
its pin follows the default branch: every update brings whatever was pushed there. It runs
in the daemon that holds the guest's credentials, so its moves are part of the update read
([nix](../nix/SKILL.md#package-updates)). [Better Paseo](https://paseo.sh/plugins/roundreddot/better-paseo)
(a task board across devices and a reworked chat timeline) has a build step, which Paseo never runs for a
directory source, so [better-paseo.nix](../../../pkgs/better-paseo.nix) runs it from the `type = "fetch"` pin
`better-paseo`, which follows its plain version tags, with no `v`: production `node_modules` from its lock
file and the client prebuilt. The `better-paseo` check is that same build, so CI builds every pin move before
a deploy would. A built path cannot be read while evaluating, so the plugin assertion in agents.nix
leaves a built plugin to its build, which fails without `paseo-plugin.json`. It keeps its settings, task titles
and an optional translation API key (a `0600` file, unencrypted) under `~/.paseo/plugin-data/better-paseo`, and
checks plugins.paseo.sh, GitHub and npm for updates to itself and the agent CLIs without installing any,
and fetches link favicons through Google's favicon service. PDF files open in a panel from upstream's
`pdf-panel` example, taken from the `paseo` pin itself, so it moves with the daemon; Markdown,
HTML and images are built in, and Android cannot show a PDF inline. Paseo's built-ins run regardless, except voice: dictation
is turned off, and voice mode stays at its default of off, so the daemon downloads no speech model. Its usage sources (Claude,
Codex, Z.ai, Kimi, MiniMax, Cursor) feed the Usage card that `daemon.usage.enabled` turns on. Its
opt-in providers (Hermes, goose, fx, Hoplite) stay off until `agents.providers.ID` names one, and
Hermes would also need its CLI and credentials in this guest. Its tunnel providers publish nothing:
the tailnet policy gives no node the `funnel` attribute, and the guest has no `cloudflared`, though an
agent that installs one could open a quick tunnel from its shell, as it can any outbound connection. Traffic to the daemon is plain HTTP inside
the tailnet's WireGuard.

## Credentials

Whatever the guest holds, an injected prompt can use or leak. Bastion decrypts the Paseo password,
the Grafana token and the forge token (from `secrets/hosts/bastion.yaml`), pi's three provider keys, the TypeSafe key and the GitHub token (from `secrets/shared/agents.yaml`) into the same read-only share as the tailnet key, owned by uid 1000,
the uid of `marcos` in the guest and on bastion ([agents.nix](../../../modules/agents.nix) pins both), and every shell in the guest exports them; a changed token
restarts the guest, through `agents-restart`.

- Claude Code: the operator signs in once over SSH (`claude`, then `/login`); the session lands in
  `~/.claude` on `home.img` and survives restarts. Unlike a `claude setup-token` token it carries
  Remote Control and the account's connectors, and is revoked from the account's settings.
  `agents/claude-token` stays out of the guest: bastion decrypts it only for JobOps, the hermes
  guest and the reviewer's Actions secret ([jobops](../services/jobops.md),
  [hermes](hermes.md#credentials), [forgejo](../services/forgejo.md)).
- `agents/{zai,kimi,minimax}-api-key`: pi's keys for the Z.ai Coding Plan, Kimi For Coding and
  MiniMax, exported as `ZAI_API_KEY`, `KIMI_API_KEY` and `MINIMAX_API_KEY`, which pi's built-in
  `zai`, `kimi-coding` and `minimax` providers read. A `/login` credential pi stored in
  `~/.pi/agent/auth.json` wins over these variables; `pi auth logout PROVIDER` drops it. Each is a subscription key that can spend
  that plan's quota; revoke it in that provider's console. MinusPod on bastion spends the MiniMax plan
  on the same key ([minuspod](../services/minuspod.md)), and Hermes holds all three ([hermes.md](hermes.md#credentials)). For the
  operator's ChatGPT subscription the operator signs pi in once over SSH (`/login`, provider
  `openai-codex`); the session lands in that file on `home.img`, survives restarts, is usable and
  leakable like the keys above, and is revoked from that account's settings.
- `agents/typesafe-api-key`: the TypeSafe key, exported as `TYPESAFE_API_KEY`, which code the
  agents write against Jev reads. Every call is billed per token; revoke it in TypeSafe's console.
- `agents/github-token`: a classic GitHub token with no scopes, so it reads public repositories
  and nothing else, exported as `GITHUB_PERSONAL_ACCESS_TOKEN` for the GitHub MCP server, which the
  agents get read-only (context, repos, issues and pull requests), and as `GITHUB_TOKEN`, which
  tack, `gh` and `update-pins` read for their GitHub calls. `GITHUB_TOKEN` overrides any stored
  `gh auth login` session in the guest, which has none. Revoke it in GitHub's settings.

The Cursor CLI holds no secret of the repository: the operator signs it in once over SSH with the Cursor account
(`NO_OPEN_BROWSER=1 cursor-agent login`, opening the printed link elsewhere), and the session lands in its `auth.json` in `marcos`'s home, `/home/marcos` on `home.img`,
where it survives restarts and is not backed up. Codex is signed in the same way with the operator's ChatGPT account
(`codex login --device-auth`), its session in `~/.codex/auth.json`. Each is a whole-account session for that service,
usable and leakable like the tokens above; revoke it from the service's own account page.

Commits made in the guest carry the operator's Git identity, which
[git.nix](../../../modules/git.nix) gives the guest and the workstations alike, and no Claude
attribution, which the managed settings blank.

The share holds nothing else of bastion's. No sops identity, deploy key, build key or cache write
access goes in.
