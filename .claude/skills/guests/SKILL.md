---
name: guests
description: "The MicroVMs on bastion: the agents guest where Claude Code and the other coding agents run unattended (its disks, WAN-only network, tailnet node, Paseo, the GitHub App token and other credentials it holds) and the Hermes guest running Nous Research's Hermes Agent behind a Telegram bot on the operator's ChatGPT subscription; and the bubblewrap jail that runs pi or Claude Code on the workstations for attended work on the televisions, a phone or local files. Use before touching modules/{agents,claude,hermes,_guest,jail}.nix or the microvm, paseo and hermes-agent inputs, changing what a guest reaches or holds, or debugging a guest's boot, network, sign-in or bot."
---

# Guests

Read the file for the guest you touch; each holds what its module cannot say.

| File | Guest | Modules |
|---|---|---|
| [agents.md](agents.md) | Coding agents, Paseo, the GitHub App token | `agents.nix`, `claude.nix` |
| [hermes.md](hermes.md) | Hermes Agent behind Telegram | `hermes.nix`, `_hermes.nix` |
| [jail.md](jail.md) | The workstations' jail for attended agent work | `jail.nix` |

Both of bastion's guests are built from [_guest.nix](../../../modules/_guest.nix): the
cloud-hypervisor guest, its tap and /24, and the nftables table that confines it. Memory: each
guest's `mem` is a ceiling, not a reservation: the balloon's free page reporting hands pages the
guest's allocator frees back to bastion, but not its page cache or its memory-backed root, so after a
build that reads much of the store a guest can still hold close to `mem`; and
zram swap compresses the guest's own pages before its kernel kills a process. What each guest
reaches and holds is in its file.

A guest's table also logs, once a day for each port, a new connection the guest opens to a port
other than DNS, the web's, NTP's and Tailscale's, as `NAME-egress:` in bastion's kernel log: a
probe that drops nothing, there to size an allowlist of ports before one is enforced. A switch
that changes bastion's ruleset, or a reboot, empties the sets that remember the ports, so each is
logged again; a set that fills stops logging new ports until its entries expire.
