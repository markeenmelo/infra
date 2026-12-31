---
name: services
description: "The apps on bastion: Authelia and the shared PostgreSQL, the lldap directory, OpenCloud, Radicale calendars and contacts, Immich, Jellyfin and nixflix, the arr apps, Aurral music and Soulseek with their PIA VPN namespace, the JobOps job search tracker, Invidious and its companion, the MinusPod podcast ad remover, the oPodSync podcast sync server, SearXNG search, the Miniflux feed reader, the SparkyFitness tracker, the Mealie recipe book, Home Assistant, the Wallos subscription tracker, the Actual budget, Frigate cameras, the Dorian bot, the Xuxulo Call of Cthulhu table, the Forgejo Git forge, its CI runners and Renovate, monitoring (Prometheus, Loki, Alloy, Grafana, alerts, ntfy), the Homepage start page, the game download cache, the Minecraft servers, niks3 and Garage, the binary cache and its object store. Use before touching modules/services/ or their pkgs/NAME.nix pins, adding a person or an app, rotating an app credential, or debugging sign-in, sync, feeds, recipes, budgets, transcoding, downloads, cameras, alerts or notifications."
---

# Services

Read the file for the app you touch; each holds what its module cannot say: procedures, gotchas
and the decisions taken against.

| File | App | Modules |
|---|---|---|
| [identity.md](identity.md) | Authelia, OIDC clients, shared PostgreSQL | `authelia.nix`, `postgresql.nix` |
| [lldap.md](lldap.md) | lldap, the directory of people, groups and passwords behind Authelia, Jellyfin and Seerr | `lldap.nix` |
| [opencloud.md](opencloud.md) | OpenCloud file sync | `opencloud.nix` |
| [calendar.md](calendar.md) | Radicale CalDAV and CardDAV behind OpenCloud | `radicale.nix` |
| [immich.md](immich.md) | Immich photos | `immich.nix` |
| [jellyfin.md](jellyfin.md) | Jellyfin through nixflix | `jellyfin.nix`, `nixflix.nix` |
| [arr.md](arr.md) | Sonarr, Radarr, Aurral music, slskd (Soulseek), Prowlarr, SABnzbd, Seerr, Recyclarr | `arr.nix`, `vpn-watch.nix`, `pkgs/easynews-indexer.nix` |
| [jobops.md](jobops.md) | JobOps job search tracker | `jobops.nix`, `pkgs/jobops.nix`, `pkgs/jobops-latex.nix`, `pkgs/camoufox.nix` |
| [invidious.md](invidious.md) | Invidious YouTube frontend and its companion, with the browser extensions | `invidious.nix`, `pkgs/invidious-companion.nix` |
| [minuspod.md](minuspod.md) | MinusPod podcast ad remover | `minuspod.nix`, `pkgs/minuspod.nix` |
| [opodsync.md](opodsync.md) | oPodSync podcast sync: follows and listening history between AntennaPod and MinusPod | `opodsync.nix` |
| [searxng.md](searxng.md) | SearXNG metasearch, Zen's default engine and the agents' web search | `searxng.nix` |
| [miniflux.md](miniflux.md) | Miniflux feed reader, its declared feeds and the phone apps | `miniflux.nix` |
| [sparkyfitness.md](sparkyfitness.md) | SparkyFitness food, weight and exercise tracker, its MCP | `sparkyfitness.nix` |
| [mealie.md](mealie.md) | Mealie recipes and meal plans | `mealie.nix` |
| [wallos.md](wallos.md) | Wallos subscription tracker | `wallos.nix`, `pkgs/wallos.nix` |
| [actual.md](actual.md) | Actual envelope budget and its sign-in | `actual.nix` |
| [home-assistant.md](home-assistant.md) | Home Assistant | `home-assistant.nix`, `pkgs/ecovacs-login.nix`, `pkgs/blink-instant-events.nix`, `pkgs/parcels.nix`, `pkgs/pipup.nix` |
| [frigate.md](frigate.md) | Frigate NVR | `frigate.nix` |
| [dorian.md](dorian.md) | Dorian Discord dice bot | `dorian.nix`, `pkgs/dorian.nix` |
| [xuxulo.md](xuxulo.md) | Xuxulo, the Call of Cthulhu table, behind forward-auth | `xuxulo.nix` |
| [forgejo.md](forgejo.md) | Forgejo Git forge, its SSH server, Authelia sign-in, the CI runners and Renovate | `forgejo.nix`, `forgejo-runner.nix`, `renovate.nix` |
| [monitoring.md](monitoring.md) | Prometheus, Loki, Alloy, Grafana, alerts, ntfy | `monitoring.nix`, `ntfy.nix` |
| [homepage.md](homepage.md) | Homepage, the start page with the fleet's health and links to every app, behind forward-auth | `homepage.nix` |
| [lancache.md](lancache.md) | Game and Windows Update download cache | `lancache.nix` |
| [minecraft.md](minecraft.md) | The two Minecraft servers Ian and the operator play on | `minecraft.nix`, `pkgs/forge-server.nix` |
| [niks3.md](niks3.md) | niks3, the binary cache in front of Garage | `niks3.nix` |
| [garage.md](garage.md) | Garage, the binary cache's object store | `garage.nix` |

The rules apps share live elsewhere: reach through the proxies in the
[proxy skill](../proxy/SKILL.md), sign-in and the shared PostgreSQL in [identity.md](identity.md),
datasets in [data.nix](../../../modules/hosts/bastion/data.nix), uids pinned by each module ([nix skill](../nix/SKILL.md)), backup roots in the
[backups skill](../backups/SKILL.md), and how a unit reads a secret in the
[operating: secrets](../operating/secrets.md). Not every app follows them:
oPodSync and Invidious keep their own logins, JobOps keeps its own for Hermes alone, lldap asks for its own password behind Authelia,
Home Assistant lets the tablet in by its address, Jellyfin takes
[lldap](lldap.md) passwords from Seerr alone,
SearXNG and the ntfy `alerts` topic have none, Radicale is reached with OpenCloud app tokens, the Minecraft servers trust the tailnet alone, Dorian serves
nothing, OpenCloud keeps its own secrets in a generated config. Each file says where its app differs.
