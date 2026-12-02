# Agent jail

[jail.nix](../../../modules/jail.nix) gives thinkpad and beast `agent`, which runs pi or Claude Code in a
bubblewrap jail for attended work the agents guest cannot reach: the televisions, a phone on USB,
files on the workstation. It is not the boundary the guest is. The jail runs as the operator and
shares the workstation's kernel, so what escapes it holds everything the operator does; unattended
work stays in the guest ([agents.md](agents.md)).

```sh
agent                      # pi, in the current project directory
agent --claude             # Claude Code instead, with its permission prompts
agent --tv                 # and the televisions, for adb
agent --phone              # and every USB device you can open, for adb to a phone
agent --ro ~/Documents/x   # and a directory, read-only
agent -- adb devices       # another program from the jail's tools
agent --help               # the same, in short
```

The switches combine in any order, before the command.

- **Files:** the jail sees the Nix store, `/etc`, the directory it was started in and what `--ro`
  names, all read-only. It writes only in its own home, so what it produces is found under
  `~/.local/state/agent-jail` (`agent-jail-claude` with `--claude`). That tree is the agent's: read a file there by its path and do not
  `cd` into it, since a `.git` the agent left would have its settings run by the prompt's own
  `git status`. Its home is `~/.local/state/agent-jail`, so pi's sessions and adb's key
  persist there and nothing of the operator's home is visible: no SSH or Bitwarden socket, no
  sops key, no browser profile, no session bus, no Nix daemon. The start directory and every
  `--ro` path are checked the same way: refused when they are the home, a hidden directory of it,
  a directory above it such as `/home` or `/`, whose bind would lay the real home over the jail's,
  or anything in or above `/run`, `/persist`, `/nix`, `/etc`, `/proc`, `/sys`, `/dev`, `/tmp` and
  `/var`: `/tmp` holds sockets of the session, an X server's and tmux's among them.
  Nothing the operator later runs is writable from inside: an agent that could write the start
  directory could leave an `.envrc`, a `flake.nix` or a `.git` whose settings the shell prompt's
  own `git status` would run as the operator.
- **Network:** the jail has its own network namespace, which pasta connects to the outside, so
  its loopback is its own, where adb's server listens, and it sees none of the workstation's
  loopback services or abstract Unix sockets, such as an X server's. `agent` starts it as a
  system unit running as the operator, through `sudo`, because systemd's address filter, which
  pasta's connections pass, holds only there; a user unit ignores it. The filter denies every
  private, CGNAT, loopback and link-local range and all of IPv6, which leaves the internet over
  IPv4, and admits loopback, which inside the namespace is
  the jail's own: the filter covers every process of the unit, the jailed ones too. On the thinkpad
  it also admits beast's tailnet address, for the model. `--tv` adds the two televisions'
  addresses, which are `shared` clients in [opentofu/unifi](../../../opentofu/unifi/main.tf). The
  filter is by address, not port, so the jail reaches every port those addresses answer on.
  From the thinkpad, for beast, that is what beast's firewall and the tailnet policy admit. On
  beast itself the jail is given no address of beast's, which would be local there and reach every
  service bound to it past the firewall: the model's socket unit also listens on a Unix socket only
  the operator opens, the jail binds that one file, and a forwarder inside presents it on the
  jail's own loopback.
- **Model:** pi starts on beast's local model, through a `models.json` and a `settings.json` bound
  read-only, and pi's own startup requests are off; the hosted providers are a `/model` away. The
  settings size pi's compaction for that model's window, which pi's defaults, made for hosted
  models, would exceed; the window is small, so long tool output still crowds it.
- **Hosted models:** the jail holds the agent guest's credentials from `secrets/shared/agents.yaml`:
  Claude Code's token and pi's Z.ai, Kimi and MiniMax keys, each readable only by the operator
  on the workstation, bound read-only and exported under the guest's variable names
  ([_agent-keys.nix](../../../modules/_agent-keys.nix) holds the one list), so pi's built-in
  providers and `--claude`'s Claude Code sign in as the guest's do. The agent can read them and
  send them out over the internet the jail reaches; rotate them as the guest's ([agents.md](agents.md#credentials)).
  `/etc/claude-code/managed-settings.json` disables bypass mode, every hook and the status line,
  and admits no permission rule and no MCP server but its own, of which it has none; and the
  jail's `~/.claude/settings.json` is an empty file bound read-only. Without these, a session in
  that home could leave a hook, an allow rule, an `apiKeyHelper` or a server that the next `--claude` would run without a prompt. Nor
  is a home a boundary between the sessions that share it: a `~/.bashrc`, which Claude Code's
  shell sources, or a `~/.claude/CLAUDE.md` left there runs or steers the next session. So
  `--claude` gets its own home, `~/.local/state/agent-jail-claude`, which pi and `agent -- COMMAND`
  never see; what Claude Code writes there passes its prompts, and `agent --claude -- COMMAND`,
  which runs in that home without them, is for the operator's own commands. Its updater and non-essential traffic are off.
  Its state, `~/.claude`, lives in that home.
- **Phone:** `--phone` binds `/dev/bus/usb` and `/sys`, which is every USB device the operator's
  account may open, not the phone alone: a security key or a smartcard reader too, so unplug those
  first. adb's key lives in the jail's home, so
  authorize it on the phone without "always allow" and unplug when done: an agent with adb reads
  notifications and app data.
