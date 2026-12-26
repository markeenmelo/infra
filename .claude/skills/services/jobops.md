# JobOps

[jobops.nix](../../../modules/services/jobops.nix) runs [JobOps](https://github.com/DaKheera47/Job-Ops), a
job search tracker that scrapes the job boards, scores each listing and rewrites the resume for it
with a model the user configures, at `jobops.DOMAIN` through the LAN proxy, on the LAN and the
tailnet ([proxy skill](../proxy/SKILL.md)).

nixpkgs has neither a package nor a module for it, so [pkgs/jobops.nix](../../../pkgs/jobops.nix) builds the release its pin
names: a Node monorepo, run from its TypeScript through tsx, whose lockfile is completed while its dependencies are fetched. The programs it starts come from nixpkgs (Typst, python-jobspy, and Xvfb,
x11vnc and noVNC for the challenge viewer), besides Claude Code (below) and Camoufox, the patched Firefox it opens
Hiring Cafe, Gradcracker, Naukri and UK Visa Jobs with. Upstream's image also carries the Codex CLI, which the unit does not, so that provider fails if picked in its UI.

[pkgs/camoufox.nix](../../../pkgs/camoufox.nix) patches Camoufox's own release, over a gigabyte, for NixOS. Its pin is frozen, since JobOps' `@camoufox/camoufox` and Playwright drive only
the builds they know: the package's check opens a page in it through JobOps' own Playwright, so a release whose Playwright no longer
speaks to it fails there. Then move the version in the pin's URL by hand to the newest stable release and run
`nix run .#tack -- update camoufox`; from beta.45 upstream names its files `camoucat`. At its first start the launcher downloads two things
into the cache directory: its fingerprint model from GitHub, by checksum, and uBlock Origin's newest version from Mozilla.

The unit runs in the arr apps' PIA namespace ([arr](arr.md)), so its scraping leaves only
through the tunnel and the home address never touches the boards; it needs `arr` on the same host,
which an assertion holds, and vpn-watch restarts it with the tunnel. The `arr` nftables table that confines the
apps confines it too: only root and Caddy open connections to it, through its namespace port
mapping, which the namespace's DROP input policy needs as it does for the arr apps' ports (the
tunnel interface admits no new connection, since `vpn.allowedTCPPorts` is empty), and it reaches nothing on
bastion but Caddy for `auth.DOMAIN`, which its `/etc/hosts` points at the bridge. It shares that
namespace's loopback with the arr apps, whose APIs all need their keys. Job boards block VPN
addresses more often than home ones, so a search may fail or meet a Cloudflare challenge.

It runs as its own user, `jobops`, in a root that holds nothing of bastion but the store paths it needs
(systemd's `confinement`), its data, its cache and the few files under `/etc` and `/usr` the module binds. VPN-Confinement hides two host paths
that this root lacks, and systemd fails on hiding a missing path, so the module forces `InaccessiblePaths` to the same list with each one optional. Three extractors write beside their own code, so each gets
a temporary filesystem there, lost at a restart like the image's. Xvfb switches to its own uid before it compiles its keymap, so the syscall filter lets `@setuid` through, which without capabilities changes nothing. A `+` command would run inside that root too, so `jobops-data` hands `/srv/jobops` to the user from a unit of its own.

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

Its model provider defaults to the Claude Code CLI (`LLM_PROVIDER=claude_cli`, a default
only: the provider its settings store in `jobs.db`, from onboarding or the UI, wins), on the
shared subscription token ([its holders](../operating/secrets.md)): bastion
decrypts `agents/claude-token` from `secrets/shared/agents.yaml` into a `sops.templates` file that
the unit reads as its environment file, `CLAUDE_CODE_OAUTH_TOKEN`, and a changed token restarts
it. The token makes model requests only, but every process of the unit can read it. JobOps
runs `claude -p` in plan mode with no tool limit of its own, and plan mode still allows read-only
tools, so a job posting could steer the model to read the token from the environment and fetch a
URL carrying it. A managed settings file ([_claude-sealed.nix](../../../modules/services/_claude-sealed.nix)) mounted read-only at `/etc/claude-code/managed-settings.json`,
which no flag or lower settings file overrides, denies by name every tool that reads files, runs
commands, starts agents or reaches the network; the unit configures no MCP server and the policy's empty `allowedMcpServers` admits none, and Claude Code's self-updates are off (`DISABLE_UPDATES`, in the unit and the policy's `env`) so the CLI stays the one the list was read against. It cannot deny
everything with `"*"`: JobOps asks for JSON with `--json-schema`, which Claude Code answers through
its `StructuredOutput` tool. The list holds bare names only: by Claude Code's changelog, before
2.1.282 one invalid entry switched a managed `permissions` block off whole, and since 2.1.166 an
unknown tool name only warns, which holds for the pinned version. That file pins Claude Code beside the list, for MinusPod too, so the version moves by hand with its
checksum, after the list is read against the new CLI's tools. A leak would reach every other holder of the same token, as the
operator chose over a JobOps-only `claude setup-token`. Its use counts against the same
subscription limits as its other holders. The models are picked in its UI, by full name for
Haiku (`claude-haiku-5-5`): JobOps runs the CLI in plan mode, where the alias `haiku` runs Sonnet. Gmail tracking and search settings are set in
its UI and kept in its SQLite database.

Its data (`jobs.db` and the generated PDFs) is `/srv/jobops`, on the `/srv` backup root
([backups skill](../backups/SKILL.md)), which it sees at `/app/data`, the path upstream's image uses. Its cache, `/var/cache/jobops`, goes with a reboot, so the first
browser search after one downloads the browser's two files again.

LaTeX PDFs come from nixpkgs' XeLaTeX, which `TECTONIC_BIN` puts in place of upstream's Tectonic ([jobops-latex.nix](../../../pkgs/jobops-latex.nix)): Tectonic downloads its
support files at the first PDF, from a server that limits requests. The package's build renders a résumé with every section through it, so a
template that needs another LaTeX package fails there. The sample leaves out an X or Twitter profile, which fails in this layout whatever renders it: upstream's
template names an icon (`faXTwitter`) that `fontawesome5` lacks. The Typst layouts do not use it.
