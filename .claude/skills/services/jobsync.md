# JobSync

[jobsync.nix](../../../modules/jobsync.nix) runs [JobSync](https://github.com/Gsync/jobsync), a job
search tracker: applications, resumes, AI match scores against a posting and cover letters, and
scheduled searches of the job boards companies host on Greenhouse, Lever and Ashby. It is the
fleet's only container: JobSync has no nixpkgs package or NixOS module, and upstream ships only
its image. The LAN proxy serves it; it is not published.

## How it runs

The image is a store path (`dockerTools.pullImage`), loaded into podman on every start, so a boot
needs no registry and podman's storage on the rolled-back root can be lost.

The container runs as root at first, on podman's default bridge rather than the host network, so
it cannot reach the services bastion keeps on loopback (Caddy's admin API, the monitoring
stack) whose loopback guards let root through. Only `127.0.0.1:3737` is published, for the LAN
proxy. The module's `jobsync` table drops every new connection from the bridge to bastion
itself but PostgreSQL's, ahead of the openings the firewall gives every interface (the LAN
proxy's 80 and 443, the game cache), and rejects forwarded traffic to private, tailnet and
link-local addresses, so the app reaches the internet but not bastion's apps, the LAN or the
tailnet. The bridge has podman's DNS off, so the container resolves through bastion's upstream
resolver, the LAN gateway, the one private address it may reach, on port 53 alone.

That fence holds only while the ruleset is loaded, so the container unit requires
`nftables.service` and starts after it: a ruleset that fails to load keeps JobSync down, and
stopping the ruleset stops it. Netavark's own NAT for the bridge and the published port survives
a firewall reload, because bastion's ruleset deletes only the tables NixOS declares
(`flushRuleset` is off when tables are declared).

The entrypoint runs the Prisma migrations as root, then `chown -R`s `/data` to the image's
`nextjs` user, uid 1001, and drops to it. On bastion that uid and gid belong to a locked
`jobsync` system account, so no later user takes the uploaded resumes in `/srv/jobsync`. Rootful
podman maps container root to host root, so the container keeps only the capabilities the
entrypoint's chown and user switch need, with `no-new-privileges`; if a new release needs more,
the container fails at start and its journal names the denied operation.

The database is `jobsync` in the shared PostgreSQL, reached over TCP from the bridge with a
password: the `pg_hba` line admits only the `jobsync` role from the bridge's subnet, since peer
authentication cannot map the container's uids. `jobsync-database.service` sets the role's
password from the secret before the container starts. Backups take both the dump and
`/srv/jobsync` without a declaration of their own ([backups skill](../backups/SKILL.md)).

## Accounts and AI keys

JobSync keeps its own accounts and anyone who reaches the page can sign up; upstream has no switch
to close sign-up. Hosted model API keys are entered in its settings and stored encrypted with
`jobsync/encryption-key`; losing that key loses the stored API keys, not the data.

The OpenAI-compatible provider is the exception: JobSync reads its key only from the server's
environment and sends it only to the URL in `OPENAI_COMPATIBLE_BASE_URL`, so the module sets
that URL (MiniMax's API) and the key is `agents/minimax-api-key` from `secrets/shared/agents.yaml`, the one pi uses ([guests: agents](../guests/agents.md#credentials)), so rotating it there rotates both. The URL entered
in JobSync's settings must match it, or the provider answers 401. Coding plans from Z.ai and
Kimi forbid use outside their listed coding tools; MiniMax's plan key is the operator's call.

The MCP endpoint, `/api/mcp` on the app's hostname, is on. Each client authenticates with a
personal access token a person generates under Settings, Access Tokens; a token acts as that
person with its scopes, expires in at most a year, and names the source of the jobs it adds.

## Secrets

`jobsync/auth-secret`, `jobsync/encryption-key` and `jobsync/database-password` in
`secrets/hosts/bastion.yaml`, rendered into the container's environment file. The password is hex
because it sits in a URL. The MiniMax key is pi's, from `secrets/shared/agents.yaml` (above).

```sh
f=secrets/hosts/bastion.yaml
openssl rand -base64 32 | tr -d '\n' | jaq -R . | sops set --value-stdin $f '["jobsync"]["auth-secret"]'
openssl rand -base64 32 | tr -d '\n' | jaq -R . | sops set --value-stdin $f '["jobsync"]["encryption-key"]'
openssl rand -hex 32 | tr -d '\n' | jaq -R . | sops set --value-stdin $f '["jobsync"]["database-password"]'
```

## Updates

`nix run .#update` does not move the image. Read the release notes, then take the new tag's digest
and hash into the module:

```sh
nix run nixpkgs#nix-prefetch-docker -- --image-name ghcr.io/gsync/jobsync --image-tag TAG --os linux --arch amd64
```
