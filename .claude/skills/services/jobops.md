# JobOps

[jobops.nix](../../../modules/jobops.nix) runs [JobOps](https://github.com/DaKheera47/Job-Ops), a
job search tracker that scrapes the job boards, scores each listing and rewrites the resume for it
with a model the user configures, at `jobops.DOMAIN` through the LAN proxy, on the LAN and the
tailnet ([proxy skill](../proxy/SKILL.md)).

JobOps is a container because it has no NixOS module or nixpkgs package, and its image
bundles a Node monorepo run through tsx, Python jobspy with Playwright's Firefox, Camoufox, Tectonic,
Typst and the Claude and Codex CLIs. The image is a release's linux/amd64 manifest fetched by
digest into the store (`dockerTools.pullImage`), so a boot loads it from there or the binary cache
and needs neither ghcr.io nor its tag; at several gigabytes it weighs on every bastion closure and
the cache, and podman loads it again at each start. `nix run .#update` moves it to the newest
release tag's amd64 digest with its hash, downloading it only when the digest or tag moves ([nix skill](../nix/SKILL.md#package-updates)). The
Claude Code it bundles is too old for the current models, so jobops.nix mounts Anthropic's own binary of a pinned
version in `/root/.local/bin`, which the image puts first on its `PATH`. Moving that version is by hand, with its hash,
after the deny list below is read against the new CLI and the policy's `readAgainst` lists it, which evaluation enforces.
The bundled one stays on the image, so `update` holds a release that bundles a version `readAgainst` does not list (from its build history):
it stays at its pin with a message, the other updates go on and `update` exits non-zero.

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
addresses more often than home ones, so a search may fail or meet a Cloudflare challenge. The image's entrypoint leaves `sh -c "… && npm run start"` as PID 1, which ignores `SIGTERM`, so the container runs with `--init`: its init passes the signal on, the container exits 143 and the unit counts that as a clean stop.

People sign in through Authelia as a public OIDC client with PKCE, so it holds no client secret.
JobOps creates no account on a first SSO sign-in: make the account in its onboarding wizard, sign
in with its password, and connect Authelia under Settings → Environment & Workspaces → Security →
Connected accounts; the password stays as a fallback on the LAN and the tailnet, and Hermes signs in
with it to drive the API ([guests: hermes](../guests/hermes.md#tools)), so changing it means storing it for
Hermes again. Until that first
account exists, its setup endpoint makes the owner of whoever calls it, from the LAN, the tailnet
or the arr namespace, so after a deploy onto an empty `/srv/jobops` finish the wizard as soon as
the unit is active and check that its user list holds only that account. Seeding the owner from
`BASIC_AUTH_USER` and `BASIC_AUTH_PASSWORD` would close that window at the cost of a secret, an
operator's choice not taken.

Its model provider defaults to the bundled Claude Code CLI (`LLM_PROVIDER=claude_cli`, a default
only: the provider its settings store in `jobs.db`, from onboarding or the UI, wins), on the
shared subscription token ([its holders](../operating/secrets.md)): bastion
decrypts `agents/claude-token` from `secrets/shared/agents.yaml` into a `sops.templates` file that
podman reads as the container's env file, `CLAUDE_CODE_OAUTH_TOKEN`, and a changed token restarts
it. The token makes model requests only, but every process in the container can read it. JobOps
runs `claude -p` in plan mode with no tool limit of its own, and plan mode still allows read-only
tools, so a job posting could steer the model to read the token from the environment and fetch a
URL carrying it. A managed settings file ([_claude-sealed-policy.nix](../../../modules/_claude-sealed-policy.nix)) mounted read-only at `/etc/claude-code/managed-settings.json`,
which no flag or lower settings file overrides, denies by name every tool that reads files, runs
commands, starts agents or reaches the network; the container configures no MCP server and the policy's empty `allowedMcpServers` admits none, and Claude Code's self-updates are off (`DISABLE_UPDATES`, in the container and the policy's `env`) so the CLI stays the one the list was read against. It cannot deny
everything with `"*"`: JobOps asks for JSON with `--json-schema`, which Claude Code answers through
its `StructuredOutput` tool. The list holds bare names only: by Claude Code's changelog, before
2.1.282 one invalid entry switched a managed `permissions` block off whole, and since 2.1.166 an
unknown tool name only warns, which holds for the version the module mounts. A JobOps release that starts another CLI than the
mounted one shows only after deploying, so every deploy of a new image reruns the tool-list check and
`sudo podman exec jobops sh -c 'command -v claude; claude --version'`, which must print the mounted path and the pinned version. A leak would reach every other holder of the same token, as the
operator chose over a JobOps-only `claude setup-token`. Its use counts against the same
subscription limits as its other holders. The models are picked in its UI, by full name for
Haiku (`claude-haiku-5-5`): JobOps runs the CLI in plan mode, where the alias `haiku` runs Sonnet. Gmail tracking and search settings are set in
its UI and kept in its SQLite database.

Its data (`jobs.db` and the generated PDFs) is `/srv/jobops`, on the `/srv` backup root
([backups skill](../backups/SKILL.md)), owned by root since the container runs as root. Tectonic's
support bundle is not kept, so the first PDF after a restart downloads it again.
