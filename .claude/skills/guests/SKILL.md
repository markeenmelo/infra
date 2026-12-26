---
name: guests
description: "The MicroVMs on bastion: the agents guest where Claude Code runs unattended (its disks, WAN-only network, tailnet node, Paseo, the forge token and other credentials it holds) and the hermes guest running the Hermes agent with its Webapp, mobile app, Claude subscription, MCP servers and calendar plugin. Use before touching modules/{agents,hermes,_microvm-guest,_microvm-host,claude,ponytail,_mcp,_agent-keys,_tailnet-resolvers,_claude-privacy}.nix or the microvm, paseo, hermes-agent and hermes-baikal inputs, changing what the guest reaches or holds, or debugging its boot, network or sign-in."
---

# Guests

[agents.md](agents.md) and [hermes.md](hermes.md) hold what the modules cannot say. What both guests share (hypervisor, tap, secrets share, accounts, resolvers, Tailscale, SSH) is [_microvm-guest.nix](../../../modules/_microvm-guest.nix), which each imports with its own addresses; their tap network and nftables table on bastion are [_microvm-host.nix](../../../modules/_microvm-host.nix), and the apps each reaches are its `fleet.web.clients` entry. The `confinement-HOST` check ([confinement.nix](../../../modules/confinement.nix)) fails when a guest's table, the arr bridge's, Wallos's, the builds' egress table, the runner's loopback table, MinusPod's or the exit nodes' is missing or loses one of the drops or rejects that confine it, matched as whole lines.

| File | Guest | Modules |
|---|---|---|
| [agents.md](agents.md) | Claude Code, Paseo, the forge token | `agents.nix`, `_microvm-guest.nix`, `claude.nix`, `ponytail.nix`, `_mcp.nix`, `_agent-keys.nix`, `_tailnet-resolvers.nix`, `_claude-privacy.nix` |
| [hermes.md](hermes.md) | Hermes agent, its health and jobs bots, Webapp and mobile app, MCP servers, calendar | `hermes.nix`, `_microvm-guest.nix` |

Memory: the guest's `mem` is a ceiling, not a reservation: the balloon's free page reporting hands pages the
guest's allocator frees back to bastion, but not its page cache or its memory-backed root, so after a
build that reads much of the store the guest can still hold close to `mem`; and
zram swap compresses the guest's own pages before its kernel kills a process. What the guest
reaches and holds is in agents.md.

The `agents` table also logs, once a day for each port, a new connection the guest opens to a port
other than DNS, the web's, NTP's and Tailscale's, as `agents-egress:` in bastion's kernel log: a
probe that drops nothing, there to size an allowlist of ports before one is enforced. A switch
that changes bastion's ruleset, or a reboot, empties the sets that remember the ports, so each is
logged again; a set that fills stops logging new ports until its entries expire.
