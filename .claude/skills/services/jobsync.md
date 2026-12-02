# JobSync

[jobsync.nix](../../../modules/jobsync.nix) runs [JobSync](https://github.com/Gsync/jobsync), a job
search tracker: applications, resumes, AI match scores against a posting and cover letters, and
scheduled searches of the job boards companies host on Greenhouse, Lever and Ashby. It is the
fleet's only container: JobSync has no nixpkgs package or NixOS module, and upstream ships only
its image. The LAN proxy serves it; it is not published.

## How it runs

The image is a store path (`dockerTools.pullImage`), loaded into podman on every start, so a boot
needs no registry and podman's storage on the rolled-back root can be lost. The container shares
the host's network, because its entrypoint binds `0.0.0.0` and it reaches the shared PostgreSQL on
`127.0.0.1`; the firewall opens nothing for it, and podman's DNS port stays closed because no
container uses podman's own network.

The entrypoint runs the Prisma migrations as root, then drops to the image's `nextjs` user, uid
1001, which owns `/srv/jobsync` (uploaded resumes) on bastion with no user of that name.

The database is `jobsync` in the shared PostgreSQL, reached over TCP with a password, since peer
authentication cannot map the container's uids. `jobsync-database.service` sets the role's
password from the secret before the container starts. Backups take both the dump and
`/srv/jobsync` without a declaration of their own ([backups skill](../backups/SKILL.md)).

## Accounts and AI keys

JobSync keeps its own accounts and anyone who reaches the page can sign up; upstream has no switch
to close sign-up. Hosted model API keys are entered in its settings and stored encrypted with
`jobsync/encryption-key`; losing that key loses the stored API keys, not the data.

## Secrets

`jobsync/auth-secret`, `jobsync/encryption-key` and `jobsync/database-password` in
`secrets/hosts/bastion.yaml`, rendered into the container's environment file. The password is hex
because it sits in a URL.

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
