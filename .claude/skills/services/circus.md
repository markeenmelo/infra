# Circus

[circus.nix](../../../modules/circus.nix) runs Circus, the fleet's CI and build farm, on bastion:
its server, its evaluator and its queue-runner, with their state in the shared PostgreSQL
(the `circus` database, dumped by the backups like the others). The evaluator polls the `main`
branch of this repository, the only one the operator approves, and evaluates `checks.x86_64-linux`,
which holds every host and VM test: the same set the `linux` job builds. Nothing from `dev` is built
here or signed with the key the hosts will trust. The queue-runner builds
nothing itself (`local_systems` is empty): it hands each derivation to an agent.

Each host in `fleet.circusAgents` imports `circus-agent` (same file) and joins with its own
`circus/join-token` from its secrets file, so one host can be shut out by rotating its token and hash without touching the others (removing a
host from the table breaks evaluation for bastion and beast, whose remote-build capacity it also holds).
The runner keeps only each token's SHA-256 (`joinTokenHash`); the agent trades the token once for its own session and keeps it
in `/var/lib/circus-agent`, persisted so a reboot does not join again under a new identity; both it and
the build logs in `/var/lib/circus` stay out of the backups, since a rebuild makes them again. Agents
upload what they build straight to Garage's `nix-cache` bucket through presigned URLs, and the
queue-runner checks each upload before it signs it with `circus/signing-key`; the server serves
`/nix-cache/` and redirects each NAR download to a short-lived Garage URL. Only these uploads count
toward `cache.gc`, which trims the least recently used objects to 200 GB once they pass 230 GB, under
[Garage's](garage.md) 250 GB bucket quota.

The server (`fleet.circusPort`) and the queue-runner (`fleet.circusRpcPort`) listen on every interface,
admitted only on `tailscale0`, and the tailnet policy grants them and Garage's port only to the agents.
The agent protocol runs in plaintext inside WireGuard. Every agent host but bastion also substitutes
from `/nix-cache/`, trusting `bastion-circus-1`: bastion keeps trusting no host's signature for its own
builds, since an output a compromised agent built would get signed all the same (the queue-runner checks
the upload, not the build). Bastion's agent still substitutes each assigned build's inputs from
`/nix-cache/`, as upstream's agent does for every build, so outputs other agents built can reach
bastion's store through Circus jobs, and from there bastion's Harmonia serves them signed with
`bastion-cache-1` to its cache clients. There is no dashboard login: password login is off and
no user exists, so only the public pages and `/nix-cache/` answer. Circus reads the S3
key's id from `CIRCUS_CACHE_UPLOAD__S3__ACCESS_KEY_ID` in a sops template, since its settings take
the id only inline; the other secrets reach the units through the upstream module's
`LoadCredential`.

Circus follows upstream's `main` (the pin's `shortcut:` says why) and no public cache holds it, so
every update builds it from source.
