# JobOps

[jobops.nix](../../../modules/jobops.nix) runs [JobOps](https://github.com/DaKheera47/Job-Ops), a
job search tracker that scrapes the job boards, scores each listing and rewrites the resume for it
with a model the user configures, at `jobops.DOMAIN` through the LAN proxy, on the LAN and the
tailnet ([proxy skill](../proxy/SKILL.md)).

It is the fleet's one container: JobOps has no NixOS module or nixpkgs package, and its image
bundles a Node monorepo run through tsx, Python jobspy with Playwright's Firefox, Camoufox, Tectonic,
Typst and the Claude and Codex CLIs. The image is a release's linux/amd64 manifest pinned by
digest, which podman pulls when its storage lacks it; that storage lives in the rolled-back root,
so the first start after each boot pulls it again through the tunnel. It is not a store
path (`dockerTools.pullImage`): unpacked it is several gigabytes, which every bastion closure, the binary
cache and each machine evaluating its hash would carry. `nix run .#update` moves it to the newest
release tag's amd64 digest and names the tag in the comment beside it ([nix skill](../nix/SKILL.md#package-updates)).

The container runs in the arr apps' PIA namespace ([arr](arr.md)), so its scraping leaves only
through the tunnel and the home address never touches the boards; it needs `arr` on the same host,
which an assertion holds. The unit is confined to the namespace and the container joins it by
path (`--network=ns:/run/netns/wg`), not by inheriting it, so `podman exec` and the image's
healthcheck, which podman runs from units of their own, land in the namespace too; vpn-watch
restarts it with the tunnel. The `arr` nftables table that confines the
apps confines it too: only root and Caddy open connections to it, through its namespace port
mapping, which the namespace's DROP input policy needs as it does for the arr apps' ports (the
tunnel interface admits no new connection, since `vpn.allowedTCPPorts` is empty), and it reaches nothing on
bastion but Caddy for `auth.DOMAIN`, which its `/etc/hosts` points at the bridge. It shares that
namespace's loopback with the arr apps, whose APIs all need their keys, and listens on the image's
own port 3001, which its built-in healthcheck probes. It is rootful with `no-new-privileges` and
podman's default capabilities; dropping them or mapping it to an unprivileged uid is untried
against an image that runs Xvfb and three browsers as root. Job boards block VPN
addresses more often than home ones, so a search may fail or meet a Cloudflare challenge.

People sign in through Authelia as a public OIDC client with PKCE, so it holds no client secret.
JobOps creates no account on a first SSO sign-in: make the account in its onboarding wizard, sign
in with its password, and connect Authelia under Settings → Environment & Workspaces → Security →
Connected accounts; the password stays as a fallback on the LAN and the tailnet. Until that first
account exists, its setup endpoint makes the owner of whoever calls it, from the LAN, the tailnet
or the arr namespace, so after a deploy onto an empty `/srv/jobops` finish the wizard as soon as
the unit is active and check that its user list holds only that account. Seeding the owner from
`BASIC_AUTH_USER` and `BASIC_AUTH_PASSWORD` would close that window at the cost of a secret, an
operator's choice not taken. Model keys, Gmail
tracking and search settings are set in its UI and kept in its SQLite database.

Its data (`jobs.db` and the generated PDFs) is `/srv/jobops`, on the `/srv` backup root
([backups skill](../backups/SKILL.md)), owned by root since the container runs as root. Tectonic's
support bundle is not kept, so the first PDF after a restart downloads it again.
