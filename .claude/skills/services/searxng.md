# SearXNG

[searxng.nix](../../../modules/services/searxng.nix) runs SearXNG on bastion at `search.DOMAIN`, behind the
LAN proxy only: it is not `public`, so a workstation off the tailnet has no search. It is Zen's
default engine (the module adds it to Zen's policies) and the agents guest's web search, through
nixpkgs' `mcp-searxng` ([guests: agents](../guests/agents.md#claude)), which needs the `json`
format the settings turn on.

It has no login and no limiter: the limiter needs Valkey and guards a public instance, and only
the household and the guest reach this one. Every engine sees bastion's WAN address.

`searx-init` generates `server.secret_key` at each run, so nothing is persisted; the key signs
nothing the instance keeps. The built-in server logs at warning level, so no query reaches the
journal or Loki, where the agents' Grafana token could read it.
