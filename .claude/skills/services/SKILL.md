---
name: services
description: "The apps on bastion: Authelia and the shared PostgreSQL, OpenCloud, Radicale calendars and contacts, Immich, Jellyfin and nixflix, the arr apps with their PIA VPN namespace, Frigate cameras, the Dorian bot, the JobSync job search tracker, the Forgejo Git forge and its CI runner, monitoring (Prometheus, Loki, Alloy, Grafana, alerts, ntfy), the game download cache, niks3 and Garage, the binary cache and its object store, the LiteLLM proxy to the operator's ChatGPT subscription. Use before touching modules/{authelia,postgresql,opencloud,radicale,immich,jellyfin,nixflix,arr,vpn-watch,frigate,dorian,jobsync,forgejo,forgejo-runner,monitoring,ntfy,lancache,niks3,prebuild,garage,litellm}.nix or their pkgs/NAME.nix pins, adding a person or an app, rotating an app credential, or debugging sign-in, sync, transcoding, downloads, cameras, alerts or notifications."
---

# Services

Read the file for the app you touch; each holds what its module cannot say: procedures, gotchas
and the decisions taken against.

| File | App | Modules |
|---|---|---|
| [identity.md](identity.md) | Authelia, OIDC clients, people, shared PostgreSQL | `authelia.nix`, `postgresql.nix` |
| [opencloud.md](opencloud.md) | OpenCloud file sync | `opencloud.nix` |
| [calendar.md](calendar.md) | Radicale CalDAV and CardDAV behind OpenCloud | `radicale.nix` |
| [immich.md](immich.md) | Immich photos | `immich.nix` |
| [jellyfin.md](jellyfin.md) | Jellyfin through nixflix | `jellyfin.nix`, `nixflix.nix` |
| [arr.md](arr.md) | Sonarr, Radarr, Prowlarr, SABnzbd, Seerr, Recyclarr | `arr.nix`, `vpn-watch.nix`, `pkgs/easynews-indexer.nix` |
| [frigate.md](frigate.md) | Frigate NVR | `frigate.nix` |
| [dorian.md](dorian.md) | Dorian Discord dice bot | `dorian.nix`, `pkgs/dorian.nix` |
| [jobsync.md](jobsync.md) | JobSync job search tracker, the one container | `jobsync.nix` |
| [forgejo.md](forgejo.md) | Forgejo Git forge, its SSH server, Authelia sign-in and the CI runner | `forgejo.nix`, `forgejo-runner.nix`, `pkgs/pr-agent.nix` |
| [monitoring.md](monitoring.md) | Prometheus, Loki, Alloy, Grafana, alerts, ntfy | `monitoring.nix`, `ntfy.nix` |
| [lancache.md](lancache.md) | Game and Windows Update download cache | `lancache.nix` |
| [niks3.md](niks3.md) | niks3, the binary cache in front of Garage, and the builds that fill it | `niks3.nix`, `prebuild.nix` |
| [garage.md](garage.md) | Garage, the binary cache's object store | `garage.nix` |
| [litellm.md](litellm.md) | LiteLLM proxy to the operator's ChatGPT subscription | `litellm.nix` |

The rules apps share live elsewhere: reach through the proxies in the
[proxy skill](../proxy/SKILL.md), sign-in and the shared PostgreSQL in [identity.md](identity.md),
datasets and pinned ids in [hosts: bastion](../hosts/bastion.md), backup roots in the
[backups skill](../backups/SKILL.md), and how a unit reads a secret in the
[operating: secrets](../operating/secrets.md). Not every app follows them: Frigate, JobSync, Prowlarr and
SABnzbd keep their own logins, Radicale is reached with OpenCloud app tokens, Dorian serves
nothing, OpenCloud keeps its own secrets in a generated config. Each file says where its app differs.
