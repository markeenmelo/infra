# Agents

[agents.nix](../../../modules/guests/agents.nix) runs one guest, `agents`, as `microvm@agents` on
bastion ([microvm.nix](https://microvm-nix.github.io/microvm.nix/) host module, cloud-hypervisor).
The guest is the boundary for unattended agents: its own kernel, no fleet secret, no route to the
LANs or the tailnet's hosts. Its forge token can push branches, though, and a branch's workflow runs
on bastion's host runner with the Actions secrets and the runner's own reach, loopback apps
included ([services: forgejo](../services/forgejo.md)): that path is accepted there, not closed here. It is not a `fleet.hosts` entry: it builds inside bastion's closure. A
bastion deploy installs the guest's new system without restarting it, since a bump would end every
session on each update; `agents-restart` names what does restart it, and anything else lands at the
next restart. `microvm@agents` requires `install-microvm-agents` because upstream only orders the
two, so a restart could boot the previous system.

cloud-hypervisor, not QEMU: the QEMU runner opens its disks with io_uring, which
[server.nix](../../../modules/operating/server.nix) disables. It cannot pass systemd credentials, so secrets
come over a read-only virtiofs share. `microvm.vsock.cid` stays unset, despite the evaluation
warning, so the guest has no channel to the host's systemd. Userborn starts from an empty directory
because it skips a pinned account whose id an old `uid-map` holds. The guest does not boot through
nixos-init, which refuses the `postBootCommands` microvm.nix loads the store's database with.

## Disks

`/var/lib/microvms` is the dataset `apps/agents` ([data.nix](../../../modules/hosts/bastion/data.nix));
the backups take only the hermes guest from it, so nothing of this guest is kept: work that matters is pushed. `store.img`, the overlay over the
read-only store, is deleted before every start because the guest's Nix database starts empty;
`state.img` holds `/var/lib` (tailnet node, accounts, SSH host key); `home.img` holds `/home`; the
root is memory. Builds are capped and the OOM killer's first choice, so a large build fails rather
than the agents. Evaluating the whole flake fits only while no build runs and few sessions are busy,
never several at once; [CLAUDE.md](../../../CLAUDE.md#method) says what to run instead.

Everything in `home.img` is the agent's to write and outlives restarts: Claude Code's memory, Paseo's
schedules, Orca's device pairings (`orca pair devices` lists them), shell startup files, Git hooks, programs. A session steered by something it read can leave
any of those behind for later sessions, and nothing tells a planted one from a kept one. The reset
is deleting `home.img` with the guest stopped; checkouts, Paseo's state, Orca's with every pairing, the memory and the Claude
Code sign-in go with it, while the tailnet login and SSH host key in `state.img` stay.

Home Manager remakes its links at every restart. A file an agent left in one's way is moved aside as
`.backup`; a link left in the way fails that activation.

## Network

The guest's tap carries a /24 that only bastion and the guest sit on. The `agents` nftables table
lets the guest reach only the internet, masqueraded: nothing to bastion itself, private, CGNAT,
link-local or multicast addresses, the tailnet interface or IPv6, and it drops new connections
forwarded towards the guest. Its journal stays off the console,
so nothing it logs lands in bastion's journal. `microvm@agents` requires `nftables.service`: a
firewall that fails to load keeps the guest down, and one that is stopped or restarted takes it
along. A switch reloads the ruleset and leaves the guest alone.

The guest joins the tailnet as `tag:agent` ([main.tf](../../../opentofu/tailscale/main.tf)): admin
clients reach its port 22, the Paseo and Orca ports, and the operator alone Rex's login port (7297, served by
Tailscale Serve, which opens a shell holding every token), and the tag's one grant is bastion's port 443, the LAN
proxy. The guest resolves the names `reaches` lists in agents.nix (Grafana, the forge, SearXNG) to
bastion through its hosts file, and the proxy aborts every other name from the guest's tailnet
addresses, which agents.nix pins. A guest that rejoins the tailnet with new addresses (its
`state.img` deleted) gets them written there, or the proxy serves it every app's sign-in page again;
`tofu tailscale plan` fails on either guest until they match, and while the old node is still in the tailnet beside the new one (the `pinned` data source in main.tf, which also checks the edge against `fleet.hosts.edge.tailnetAddress6`); with no node at all it only warns, so the apply that mints the rejoin key still runs.
The policy's tests keep the cache, the state database and bastion's DNS out. Its auth key,
`agents/tailscale-auth-key` in `secrets/hosts/bastion.yaml`, is moved from the `enrollment_keys`
output like a host's ([operating: tailnet](../operating/tailnet.md)) and read only while `state.img`
holds no login, so a refreshed key does not restart the guest.

Two limits of filtering by destination address:

- The home gateway's WAN address is public, so the guest reaches the gateway there, masqueraded as
  bastion: its DNS and NTP. Its HTTPS interface there is closed in the UniFi policy
  ([opentofu skill](../opentofu/SKILL.md)), which admits bastion to the homelab address alone.
- A tailnet peer on a home LAN cannot reach the guest directly, so its sessions go through a relay.

## Access

`ssh marcos@agents` with the operator's login key; `marcos` has no sudo, which neither guest installs, and there is no root login,
so a change to the guest is a change to agents.nix. The guest runs `marcos`'s Rex server
([rex.nix](../../../modules/desktop/rex.nix)), so its terminals, which see every credential the guest holds,
outlive the connection. Zed opens it as a remote project over SSH: `~/.zed_server` links nixpkgs'
Zed server, the desktops' build, so Zed downloads nothing, and a desktop Zed of another version finds
no matching server. Zed's agent panel in that project runs the Claude Code agent (over ACP) that the
guest's own Zed settings declare, started by the remote server with the shell's exported tokens.

Lingering starts `marcos`'s user manager at boot, so a user unit an agent enables on `home.img` runs
with those credentials and no session open; that is accepted beside what agents can already write
that runs again, such as hooks in the mutable `~/.claude/settings.json`. Look there first when the
guest does something nobody started.

## Claude

`nixos.claude-agent` in [claude.nix](../../../modules/guests/claude.nix) sets Claude Code's plugins, MCP
servers ([_mcp.nix](../../../modules/guests/_mcp.nix)) and model as managed settings, so none depends on the
agent's home. The Grafana server is read-only, on a Viewer token;
SearXNG is bastion's ([services: searxng](../services/searxng.md)). The forge token reaches `tea` through
a login file on tmpfs and Git through a credential helper reading the share, never the store or
`home.img`. Paseo offers the forge's pull requests
only through a login in `tea login list`, not a token in the environment. There is no Bash sandbox:
the guest is the boundary. The account's claude.ai connectors stay out: the managed settings set
`disableClaudeAiConnectors` ([claude.nix](../../../modules/guests/claude.nix)). Every Claude Code the fleet runs
(this guest, Zed's bridge, the hermes guest and any on a desktop) takes
[_claude-privacy.nix](../../../modules/guests/_claude-privacy.nix), which turns off its telemetry, error reports,
`/bug` and feedback survey, except the reviewer, whose workflow in `marcos/workflows` sets the same
variables itself, so change both; whether the account's conversations train models is the account's
"Help improve Claude" setting on claude.ai, outside the repository. The Grafana server leaves out the
raw `api` tool, so it reaches Grafana only through its read tools.

## Paseo

Claude Code is the only coding agent installed, under ponytail
([ponytail](https://github.com/DietrichGebert/ponytail), the `ponytail` pin). Its level is a
read-only link from [ponytail.nix](../../../modules/guests/ponytail.nix): `/ponytail LEVEL` changes it for
the session, `/ponytail default LEVEL` cannot save it, and a file put in its place is replaced at the
next activation.

Paseo's daemon and module come from upstream's flake, the `paseo` pin, built
against our nixpkgs. What a session reads from
Grafana, logs with host names, addresses, user names and request paths, goes to Anthropic. Only the
skill directory of the `typesafe-skills` pin is copied, never its plugin manifest, so an upstream
commit cannot add hooks, commands or MCP servers; its moves are instructions Claude Code follows,
part of the update read.

The workstations and the guest ship jaq instead of jq ([shell.nix](../../../modules/desktop/shell.nix)); the guest carries both, so
an agent that reaches for `jq` gets jq itself.
Python 3 (nixpkgs' `python3`, no extra modules) is on the PATH for the scripts agents write and run.

The [Paseo](https://paseo.sh) daemon runs agents as `marcos` with the same tokens a shell gets. Its
port listens on loopback, served over HTTPS on the tailnet by Tailscale Serve, and is granted to admin clients alone
([opentofu skill](../opentofu/SKILL.md)); it asks every client for `agents/paseo-password`, which may
not hold a single quote, and does not start without it. The phone app, with TLS on, and a
browser on an admin device (`Mod + A` on the workstations) use `fleet.paseoUrl`, the guest's full tailnet name: the
certificate covers no other, and the daemon refuses `agents` alone.

- The `https://app.paseo.sh` origin is dropped, so a web page elsewhere cannot drive the daemon, and
  the browser tools are off, since their tabs would browse from the workstation, outside the guest.
- Paseo's MCP server is in every agent, so any session can start, prompt and stop other agents and
  create schedules.
- The unit rewrites `~/.paseo/config.json` at every start, so an app's setting or installed plugin
  lasts until the next restart: a plugin is a `plugins.ID` source in agents.nix.
- `paseo-kit` ([Host monitor](https://paseo.sh/plugins/a31521424/host-monitor)) runs in the daemon that
  holds the credentials, so its pin is [frozen](../nix/SKILL.md#what-moves-a-pin).
- Paseo never runs a directory source's build step, so
  [better-paseo.nix](../../../pkgs/better-paseo.nix) builds [Better Paseo](https://paseo.sh/plugins/roundreddot/better-paseo), which follows plain version
  tags with no `v`, and its check builds every
  pin move in CI. It keeps an optional translation API key unencrypted under
  `~/.paseo/plugin-data/better-paseo`, checks plugins.paseo.sh, GitHub and npm for updates without
  installing, and fetches favicons through Google.
- Voice is off, so no speech model is downloaded. Opt-in providers stay off until
  `agents.providers.ID` names one; Hermes would also need its CLI and credentials here.
- No node has the `funnel` attribute and the guest has no `cloudflared`, though an agent that
  installs one could open a quick tunnel, as it can any outbound connection.

## Orca

[Orca](https://orca.dev)'s server runs beside Paseo as `marcos`, from the `llm-agents` pin, whose cache bastion trusts, so
a pin move is a download, not a build. Its web client is in that package, not in upstream's server-only tarball. Like
Paseo it listens on loopback behind Tailscale Serve, for admin clients alone, but there is no
password: each device is paired once and holds its own token, so a pairing link is a credential, and
the unit prints none into the journal. As `marcos` in the guest, with `HOST` the host in `fleet.paseoUrl` and `PORT` `fleet.orcaPort`:

| To | Run |
|---|---|
| Pair a browser (`webClientUrl`) or a desktop app (`pairingUrl`) | `orca pair --address wss://HOST:PORT --json` |
| Pair the phone app | `orca pair --mobile --address wss://HOST:PORT` |
| List, revoke | `orca pair devices`, `orca pair revoke ID` |

- The login shell in `ExecStart` is what gives Orca the PATH and the exported tokens.
- State is in `~/.config/orca`, its secrets unencrypted since the guest has no keyring. It also adds
  hooks and a status line to `~/.claude/settings.json`, which do nothing outside an Orca terminal or chat.
- At start it logs that the `orcad` runtime failed a checksum, since the package patches its binaries, and
  falls back to Electron under Xvfb, which works.
- A restart of the unit ends its terminals. Orca Relay and bots need an Orca account and stay signed out.

## Credentials

Whatever the guest holds, an injected prompt can use or leak. Bastion decrypts the Paseo password,
the Grafana and forge tokens (`secrets/hosts/bastion.yaml`), the TypeSafe key and the GitHub token
(`secrets/shared/agents.yaml`) into the read-only share beside the tailnet key, owned by uid 1000,
which [agents.nix](../../../modules/guests/agents.nix) pins for `marcos` in the guest and on bastion. Every
shell exports the Grafana token, the TypeSafe key and the GitHub token; the forge token stays in its
file, read by `tea` and Git, and the Paseo password goes to the Paseo daemon, whose agents inherit it; a changed token restarts the guest through `agents-restart`.

- Claude Code: the operator signs in once over SSH (`claude`, then `/login`); the session lives in
  `~/.claude` on `home.img`. Unlike a `claude setup-token` token it carries Remote Control and the
  account's connectors (which the managed settings keep from loading), and is revoked from the
  account's settings. `agents/claude-token` stays out of the guest, though a pushed workflow could
  read the reviewer's copy (above): [secrets](../operating/secrets.md) lists its holders.
- `agents/typesafe-api-key`: billed per token; revoke it in TypeSafe's console.
- `agents/github-token`: a classic token with no scopes, so it reads public repositories and nothing
  else, for the read-only GitHub MCP server and as `GITHUB_TOKEN` for tack, `gh` and `update-pins`,
  and, as the `UPDATE_GITHUB_TOKEN` Actions secret, for tack in the daily `update` workflow.
  Revoke it in GitHub's settings.

Commits from the guest carry the operator's Git identity ([git.nix](../../../modules/desktop/git.nix)) and
no Claude attribution, which the managed settings blank.

The share holds nothing else of bastion's: no sops identity, deploy key, build key or cache write
access.
