# Circus

[circus.nix](../../../modules/circus.nix) runs Circus, the fleet's CI and build farm, on bastion:
its server, its evaluator and its queue-runner, with their state in the shared PostgreSQL
(the `circus` database, dumped by the backups like the others). The evaluator polls the `main`
branch of this repository, the only one the operator approves, and evaluates `checks.x86_64-linux`,
which holds every host and VM test: the same set the `linux` job builds. It evaluates
unrestricted (the `shortcut:` on `restrict_eval` in circus.nix), so a jobset for any other branch
needs restricted evaluation back first: the evaluator holds `circus/github-token`. Its parallel workers each
add sources to the store and look up the ones their siblings added, so bastion's Nix keeps no
negative path-info cache (`narinfo-cache-negative-ttl = 0`); the evaluator, not a trusted user, cannot
set that per evaluation, and with Nix's hour-long default a worker reports a fresh source as "not valid". Nothing from `dev` is built
here or signed with the key the hosts will trust. The queue-runner builds
nothing itself (`local_systems` is empty): it hands each derivation to an agent.

Each host in `fleet.circusAgents` imports `circus-agent` (same file) and joins with its own
`circus/join-token` from its secrets file, so one host can be shut out by rotating its token and hash without touching the others: the
queue-runner ties each session to its join token's name, which carries the first 8 characters of the
hash, so a new hash renames the token and the runner refuses every session issued under the old one. The
agent does not join again by itself: after the deploy, delete `/var/lib/circus-agent/session` on the host
that keeps its place and restart `circus-agent` (removing bastion
or beast from the table breaks evaluation of the hosts that import `remote-builds`, which take their
builders' capacity from it).
The runner keeps only each token's SHA-256 (`joinTokenHash`); the agent trades the token once for its own session and keeps it
in `/var/lib/circus-agent`, persisted (and left out of the backups) so a reboot does not join again under a new identity. The
build logs persist on their own, `/var/lib/circus/logs` with the owner and mode the upstream module
gives it, and stay out of the backups. Persisting all of `/var/lib/circus` instead mounted an empty
directory over that folder when a live switch added the mount, and the queue-runner refuses to start
without it; nothing else there needs keeping. Agents
upload what they build straight to Garage's `nix-cache` bucket through presigned URLs, and the
queue-runner checks each upload before it signs it with `circus/signing-key`; the server serves
`/nix-cache/` and redirects each NAR download to a short-lived Garage URL. Only these uploads count
toward `cache.gc`, which trims the least recently used objects to 200 GB once they pass 230 GB, under
[Garage's](garage.md) 250 GB bucket quota.

The server (`fleet.circusPort`) and the queue-runner (`fleet.circusRpcPort`) listen on every interface,
admitted only on `tailscale0`, and the tailnet policy grants them and Garage's port only to the agents.
The agent protocol runs in plaintext inside WireGuard. Every agent host also substitutes from
`/nix-cache/`, trusting `bastion-circus-1`.

**Every agent is trusted for every host, bastion included; the operator accepted this.** The
queue-runner signs whatever an agent uploads once the upload matches what the agent reported; it cannot
tell an honest build from a tampered one. Bastion's agent also
substitutes each assigned job's inputs from `/nix-cache/`, as upstream's agent does for every build.
So outputs beast or the thinkpad built become valid paths in bastion's store, bastion's own system
builds reuse them, and its Harmonia serves them signed with `bastion-cache-1`. A compromised agent
host can therefore reach every host's deployed system. Adding an agent means trusting that host this
far.

Circus's dashboard is `ci` on the LAN proxy, which everyone reaching bastion's 443 can load (the LAN,
family members, the agents guest), signed in through Authelia's public OIDC client `circus` with PKCE.
Its `lanDenied` answers `/nix-cache/` and `/prometheus` with 404 there, so those stay on the server's
own port, which the tailnet grants to the agents alone. Password login is off; the `circus-admins` group may sign in
and is mapped to Circus's admin role on every login, so dropping someone from the group takes effect at
their next sign-in or when the session expires (seven days). Without signing in, only the public pages,
`/nix-cache/` and `/prometheus` answer.
Prometheus scrapes `/prometheus` as the `circus` job, the journal carries the logs to Loki, and
every job's result goes to its commit on GitHub as a `circus/JOB` status, through the fine-grained
token `circus/github-token` (commit statuses, this repository only). Statuses land only on the
commits Circus builds, which are `main`'s. Circus reads the S3
key's id from `CIRCUS_CACHE_UPLOAD__S3__ACCESS_KEY_ID` in a sops template, since its settings take
the id only inline; the other secrets reach the units through the upstream module's
`LoadCredential`.

Circus follows upstream's `main` (the pin's `shortcut:` says why) and no public cache holds it, so
every update builds it from source.
