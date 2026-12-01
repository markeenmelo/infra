# Agent jail

[jail.nix](../../../modules/jail.nix) gives thinkpad and beast `agent`, which runs pi in a
bubblewrap jail for attended work the agents guest cannot reach: the televisions, a phone on USB,
files on the workstation. It is not the boundary the guest is. The jail runs as the operator and
shares the workstation's kernel, so what escapes it holds everything the operator does; unattended
work stays in the guest ([agents.md](agents.md)).

```sh
agent                      # pi, in the current project directory
agent --tv                 # and the televisions, for adb
agent --phone              # and USB devices, for adb to a plugged-in phone
agent --ro ~/Documents/x   # and a directory, read-only
agent -- adb devices       # another program from the jail's tools
```

`--tv` comes first; the others may repeat and combine.

- **Files:** the jail sees the Nix store, `/etc`, the directory it was started in, writable, and
  what `--ro` names. Its home is `~/.local/state/agent-jail`, so pi's sessions and adb's key
  persist there and nothing of the operator's home is visible: no SSH or Bitwarden socket, no
  sops key, no browser profile, no session bus, no Nix daemon. The start directory and every
  `--ro` path are checked the same way: refused when they are the home, a hidden directory of it,
  a directory above it such as `/home` or `/`, whose bind would lay the real home over the jail's,
  or anything in or above `/run`, `/persist`, `/nix`, `/etc`, `/proc`, `/sys`, `/dev`, `/tmp` and
  `/var`: `/tmp` holds sockets of the session, an X server's and tmux's among them. A `--ro` path
  may not hold the project either.
- **What it leaves behind:** the project directory is writable, and what an agent writes there the
  operator later runs outside the jail: an `.envrc`, a `flake.nix`, a Makefile, a script. A
  project's `.git` is bound read-only, so the agent plants no hook or Git setting and makes no
  commit; read its changes before running anything in the directory, and start it in a directory
  that is a repository.
- **Network:** the jail has its own network namespace, which pasta connects to the outside, so
  its loopback is its own, where adb's server listens, and it sees none of the workstation's
  loopback services or abstract Unix sockets, such as an X server's. `agent` starts it as a
  system unit running as the operator, through `sudo`, because systemd's address filter, which
  pasta's connections pass, holds only there; a user unit ignores it. The filter denies every
  private, CGNAT, loopback and link-local range and all of IPv6, which leaves the internet over
  IPv4, and admits beast's tailnet address, for the model. `--tv` adds the two televisions'
  addresses, which are `shared` clients in [opentofu/unifi](../../../opentofu/unifi/main.tf). The
  filter is by address, not port, so the jail reaches every port those addresses answer on:
  beast's SSH among them, for which it holds no key.
- **Model:** pi starts on beast's local model, through a `models.json` and a `settings.json` bound
  read-only; no hosted provider's key is in the jail, and pi's own startup requests are off. The
  settings size pi's compaction for that model's window, which pi's defaults, made for hosted
  models, would exceed; the window is small, so long tool output still crowds it.
- **Phone:** `--phone` binds `/dev/bus/usb` and `/sys`. adb's key lives in the jail's home, so
  authorize it on the phone without "always allow" and unplug when done: an agent with adb reads
  notifications and app data.
