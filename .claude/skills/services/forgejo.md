# Forgejo

[forgejo.nix](../../../modules/services/forgejo.nix) runs Forgejo, the fleet's Git forge, at `git.DOMAIN`.
The LAN proxy serves the web UI and HTTPS Git; it is not published. Git over SSH is Forgejo's
own SSH server on port 2222, opened on the tailnet interface only, as user `git`
(`ssh://git@git.DOMAIN:2222/OWNER/REPO.git`); the system sshd and its `AllowUsers` stay
untouched.

## Data

The repositories live in `/srv/forgejo/repositories` on `tank/forgejo`, so a clone or push wakes
`tank`'s disks and sanoid takes no hourly snapshot there. Everything else Forgejo writes (the SSH
host key, attachments, indexes, and the generated `SECRET_KEY`, `INTERNAL_TOKEN` and JWT secrets)
lives in `/srv/forgejo` on `apps/forgejo`, snapshotted hourly. Both datasets are backup roots, and
`forgejo` and `forgejo-secrets` require both mounts, so a pool that fails to import keeps Forgejo
down instead of writing to the directory beneath. The boot-time tmpfiles pass runs after
`local-fs.target`, which a `nofail` mount is not ordered before, so `forgejo-layout`, a oneshot
without a sandbox, reapplies the module's tmpfiles rules under `/srv/forgejo` once both are
mounted and before `forgejo-secrets`. That lays out and owns a freshly created dataset, which
`forgejo-secrets` needs: its sandbox binds `/srv/forgejo/custom` and fails to start when that is
missing. The `forgejo` uid and gid are pinned. The database is `forgejo` in the
shared PostgreSQL, over the socket with peer authentication, and the nightly dump takes it.
Losing `/srv/forgejo/custom/conf` breaks two-factor secrets and tokens stored encrypted with
`SECRET_KEY`; restore it with the repositories. A database restored without the dataset snapshot
of the same night can hold an older Authelia client secret than `/srv/forgejo/authelia-oauth.sha256`
records, and then every sign-in fails: delete that file before starting Forgejo, so `preStart`
writes the source again ([Sign-in](#sign-in)).

The module runs nixpkgs' `forgejo`, the newest stable release, rather than `forgejo-lts`, for
the Actions features CI uses (job summaries, server-side `if`, the rerun and job APIs); a stable
release is supported for about three months, so `nix run .#update` moves it to the next one. Each
such move runs the database migrations on start. Forgejo cannot migrate down, and a deploy that fails on another unit rolls the binary back but not the
schema, leaving Forgejo unable to start: fix that unit and deploy the same revision again. Only when
that cannot be done does it take a snapshot ([bastion](../hosts/bastion.md)): the earliest
`@deploy-` one taken at or after the failed deploy started, since the rollback's and every retry's
came after the migration. Stop PostgreSQL and every app that writes the rolled-back datasets first (Forgejo, Immich,
OpenCloud, Authelia, the arr apps); `zfs rollback -r` to it destroys the newer snapshots,
Sanoid's included, and rolls `apps/postgresql` back for every app.

## Sign-in

Only Authelia: local password sign-in and registration are off, so an OIDC sign-in only reaches an
account that already exists. Adding someone means setting `DISABLE_REGISTRATION` and
`oauth2_client.ENABLE_AUTO_REGISTRATION` back for their first sign-in: with local sign-in off,
an account made any other way cannot be linked.
The `authelia` authentication source is not in `app.ini`; the unit's `preStart` adds it on the
first start and updates it on a later one only when its settings, the client secret or the Forgejo package changed,
which `/srv/forgejo/authelia-oauth.sha256` records, so its settings live in the module. An edit to
the source in Forgejo's admin pages stays until then; deleting that file and restarting Forgejo
reapplies the module's settings. It admits only
people whose `groups` claim holds `forgejo-admins` and makes them site admins; the module gives
that group to `marcos`. Git over HTTPS and API clients (`tea`, GitNex) use access tokens created
in the user settings, since an OIDC account has no password.

## Secrets

`forgejo/oidc-client-secret`, its digest `authelia/forgejo-client-secret-hash` and
`forgejo/github-mirror-token` in `secrets/hosts/bastion.yaml`. All three must exist before the
deploy that adds the module, or sops-nix fails the activation. The mirror token is a fine-grained
GitHub token of the operator's with Contents and Workflows read and write on `markeenmelo/infra`:
GitHub refuses any push that changes `.github/workflows/` without Workflows. A token without it, or an expired one, fails the sync quietly; Forgejo shows the
error in the repository's mirror settings. Forgejo writes the token in plaintext into the remote URL
in `/srv/forgejo/repositories/marcos/infra.git/config`, so it is in `tank/forgejo`'s snapshots and
every backup, and a rotated token stays readable there until they expire; its expiry bounds that.

```sh
f=secrets/hosts/bastion.yaml
secret=$(openssl rand -hex 32)
printf %s "$secret" | jaq -R . | sops set --value-stdin $f '["forgejo"]["oidc-client-secret"]'
nix run nixpkgs#authelia -- crypto hash generate pbkdf2 --password "$secret" | awk '/Digest:/{print $2}' |
  jaq -R . | sops set --value-stdin $f '["authelia"]["forgejo-client-secret-hash"]'
unset secret
printf "GitHub mirror token: " >&2; read -rs t && echo &&
  printf %s "$t" | grep -qE '^github_pat_[A-Za-z0-9_]+$' &&
  printf %s "$t" | jaq -R . | sops set --value-stdin $f '["forgejo"]["github-mirror-token"]' ||
  echo "not stored: not a fine-grained github_pat_ token" >&2
unset t
```

## CI runner

Two runners, one module. `bastion` serves `marcos/infra` alone and is what this section describes. `projects`
([Projects](#projects)) serves every repository of `marcos` under its own account, state, cache and
memory cap, with the same sandbox and network limits.

[forgejo-runner.nix](../../../modules/services/forgejo-runner.nix) runs nixpkgs' `services.forgejo-runner` instance `bastion` (unit `forgejo-runner-bastion`) as a
runner scoped to `marcos/infra`, with the `bastion` host label, so a repository anyone else creates
cannot use it: jobs run as its fixed `forgejo-runner-bastion` account,
without containers, against bastion's Nix daemon, so a check built once is in the store for the
next run. The workflows are in `.forgejo/workflows/`; they fetch with `git` and the job token
rather than `actions/checkout`, so no third-party action runs on bastion. `review` calls the workflow infra shares with the projects ([Projects](#projects)), which runs Claude Code headless (`claude -p`, the `llm-agents`
package on the runner's path) over the base checkout and the pull request's diff as data,
with only `Read`, `Glob` and `Grep`, and posts its summary and line findings as one Forgejo review
through the job token; it reads `CLAUDE_CODE_OAUTH_TOKEN`, an Actions secret of the account `marcos`, so of every repository it owns, that
`forgejo-config` sets from `agents/claude-token` (below). `update` ([update.yml](../../../.forgejo/workflows/update.yml), which holds when it opens, skips and closes pin pull requests) pushes with `AGENTS_FORGEJO_TOKEN`, the agents account's token: Forgejo starts no workflow for an event the job token causes, so `check` and `review` would never run on its pull request. Its `tack` step alone gets `UPDATE_GITHUB_TOKEN`, so tack can tell a pin ahead from one it cannot verify; `update-pins` runs in the next step, a process tree with no ancestor holding the token. The updater runs upstream code taken that day (OpenTofu's
providers through `validate`) in the tree the token step then commits from. That step commits
through a git directory of its own, fetched afresh, with an empty `HOME` and no global or system
git config, so what the updater leaves in `.git` or the runner user's home does not configure its
git, curl or nix. Pointing the updater's `GITHUB_ENV` and `GITHUB_PATH` at `/dev/null` only
hardens: the updater runs as the runner's user, so it can still reach the real step files, the
runner's work directory and the token step's processes. Only a separate user for that step would
make it a boundary. `vulnerabilities` rewrites its report issue with the same token so the issue stays authored by `agents`, which is how the next run finds it. Forgejo reports a skipped job as `skipped`, which branch protection
counts as passing, so `review` never skips itself on a pull request that could merge: it fails on
a draft, whose review runs on the first push after it is marked ready, and on a fork's pull request, and runs on every push. It runs on `pull_request_target`, so the
workflow is always `main`'s copy, here and in `marcos/workflows`, and a pull request cannot rewrite the check that gates it; it
reads the pull request only as data. Jobs work under `/var/cache/forgejo-runner`, which
the unit lists in `ExecPaths`, so
a job runs what it downloads there, such as OpenTofu's providers. Forgejo resolves its own
hostname to loopback, so the runner and the jobs reach it through the LAN proxy. The runner is `PartOf`, `BindsTo` and `WantedBy` `forgejo.service`: it kept polling a restarted Forgejo without picking up jobs, so it stops whenever Forgejo leaves the active state, a crash included, and starts and restarts with it; a job running then is lost.

The runner takes up to four jobs at once (`capacity` in [forgejo-runner.nix](../../../modules/services/forgejo-runner.nix)), which makes `review` wait behind `check` runs less often but not never. Each job evaluates in its own process, so four full checks share the runner's memory cap (`MemoryMax`), and a job that passes it is killed inside the unit, which keeps its other jobs (`OOMPolicy`); `OOMScoreAdjust` makes a job the kernel's first choice over Forgejo and the guests when bastion itself runs out.

Anyone who can push to `marcos/infra` runs code on bastion as `forgejo-runner-bastion`, the agents
guest's `agents` account included, so an injected prompt in the guest reaches bastion's host past
the guest's own firewall. [forgejo-runner.nix](../../../modules/services/forgejo-runner.nix) keeps its jobs to loopback and public IPv4
addresses, with no IPv6 but `::1`, on both paths a job has to the network: the unit's
`IPAddressAllow` and `IPAddressDeny` cover every process the runner starts, and the `build-egress`
nftables table in [builder.nix](../../../modules/operating/builder.nix) rejects the same ranges for the `nixbld`
group and, on loopback, everything but DNS and Caddy's 443, since a fixed-output build a job asks
the daemon for runs in the host's network namespace as a build user, outside the unit, and returns
what it fetched in its log. That holds for every build on bastion, the workstations' remote builds
included. No LAN, guest or namespace address and no tailnet peer, bastion's own tailnet address
included, is reached directly. tailscaled dials the tailnet for any local user who opens its
socket, outside both paths, so the unit hides `/run/tailscale`, which `RuntimeDirectoryPreserve` keeps
across a tailscaled restart (a recreated directory would show through the mask), and the exit
nodes' socket directories admit only root. The runner runs as a fixed account, not a dynamic one, so the `runner-loopback` table can
name it: on loopback, jobs reach only DNS and port 443. What jobs still reach is the internet, the
Nix daemon and any Unix socket the user may open:
the forge and its API through `git.DOMAIN`, which bastion resolves to loopback, DNS through
resolved's loopback stub, and through the LAN proxy on `127.0.0.1:443` every app in
`fleet.web.apps`, those in another namespace and the LAN-only ones included, each behind its own
login, as from the agents guest. Jobs share that user, so a job can
read the environment of a later one and the runner's registration token under
`/run/credentials`: an Actions secret and the runner itself are in the hands of whoever can push.
The operator accepted both when choosing a runner on bastion's host over a guest. What the unit's sandbox ([forgejo-runner.nix](../../../modules/services/forgejo-runner.nix), over the settings [_sandboxed-service.nix](../../../modules/services/_sandboxed-service.nix) gives every sandboxed unit) narrows instead is a job's way from that account to root; it does not make the runner a boundary. It differs from the shared settings in three ways: netlink sockets stay, for name resolution; the privileged system calls stay allowed, harmless without capabilities, so `tar`, `cp` and `git` may still call `chown` on the account's own files, and the keyring's go instead; and a refused call returns an error rather than killing the process, so a tool that only probes for one carries on. Builds are untouched, since the daemon runs them outside the unit. A job that needs something refused fails with `Operation not permitted`: widen the unit, not the job. The runner's user
is in `allowed-users`, never
`trusted-users`, so it cannot import unsigned paths or change substituters; what its jobs build
the daemon builds, and the post-build hook uploads to the binary cache like any build on bastion.

Each runner is registered declaratively: `forgejo/runner-NAME` in `secrets/hosts/bastion.yaml`
is a 40-hex secret that Forgejo's `preStart` registers with `forgejo-cli actions register`, and the
runner connects with the UUID Forgejo derives from its first 16 characters, written as `uuid` in [forgejo-runner.nix](../../../modules/services/forgejo-runner.nix) since the module takes no UUID file; it is public, and the remaining 24 characters stay secret. The secret must be
exactly 40 characters, without a newline, and must exist before the deploy that adds the runner.
A rotation sets the secret, then writes the UUID the second command prints into `uuid` in the same
commit: nothing checks the two against each other, and a stale `uuid` leaves the runner unable to
connect, which shows only as pull requests whose checks stay pending.

```sh
openssl rand -hex 20 | tr -d '\n' | jaq -R . |
  sops set --value-stdin secrets/hosts/bastion.yaml '["forgejo"]["runner-bastion"]'
sops -d --extract '["forgejo"]["runner-bastion"]' secrets/hosts/bastion.yaml | head -c16 | od -An -tx1 |
  tr -d ' \n' | sed -E 's/(.{8})(.{4})(.{4})(.{4})(.{12})/\1-\2-\3-\4-\5\n/'   # the uuid
```

## Projects

The operator's own apps get their tooling here, each repository opting in:

- **CI**: a workflow with `runs-on: projects`. Jobs run on bastion's host as `forgejo-runner-projects`, so
  whoever can push to one of `marcos`'s repositories runs code there, and jobs of different projects share
  that account. Keep npm out of the job itself: `nix build` or `nix flake check` runs it in Nix's sandbox. A
  JavaScript package uses `importNpmLock`, not `npmDepsHash`, which Renovate cannot update.
  `marcos/xuxulo`'s `check.yml` is the one to copy: gitleaks, osv-scanner (every locked package, where Renovate sees
  only direct ones) and the flake's checks, daily too, with an issue when a daily run fails.
- **Updates**: [renovate.nix](../../../modules/services/renovate.nix) runs Renovate daily as the `renovate` account over the
  repositories in its `projects` list, with one policy for all; a `renovate.json` in a repository
  overrides it. Ordinary updates come on Mondays, seven days after release; a known vulnerability in
  a direct dependency gets a pull request on any day, without the wait. Renovate runs npm without install scripts.
  Its clones and caches are lost on reboot, on purpose. It holds no GitHub token, so release notes may be missing.
  Never list `marcos/infra`: a push there runs code beside infra's secrets, and `update` moves its pins.
- **Review**: `review.yml` in `marcos/workflows`, infra's too, public on the forge because Forgejo calls a reusable workflow of
  another repository only then. A project's own `review.yml` calls it on `pull_request_target`, passing
  `CLAUDE_CODE_OAUTH_TOKEN`, and the reviewer follows the "Review guidelines" of the project's `CLAUDE.md`.
  Whoever can push to any repository of `marcos`, `renovate` included, can read that token, which Hermes
  uses too: the operator accepted one token for all. A repository secret of the same name overrides it.
  A mistake there blocks every infra merge, since infra requires the review: try a change on a project first, and mend it
  there, where no status check is required.
- **Protection**: only the operator merges, and nobody pushes the default branch, the operator included.

To add a project, add it to `projects` (`forgejo-config` then makes `renovate` a Write collaborator,
hourly; it stays one when the entry goes, so remove it by hand), add it to `protections`, and copy xuxulo's two workflows.

`renovate` is a restricted, non-admin local user, made once by hand because its token must be in sops before
the deploy that reads it. `forgejo-config` keeps it restricted. From thinkpad; to replace the token, skip `user create`, pick
a new token name and delete the old token afterwards:

```sh
ssh -t bastion 'umask 077; f=$(systemctl show -p ExecStart --value forgejo | grep -o "/nix/store/[^ ;]*/bin/forgejo" | head -n1)
  forge() { sudo -u forgejo env FORGEJO_WORK_DIR=/srv/forgejo FORGEJO_CUSTOM=/srv/forgejo/custom "$f" admin user "$@"; }
  forge create --username renovate --email renovate@DOMAIN --random-password --restricted --must-change-password=false > /dev/null &&
  forge generate-access-token --username renovate --token-name renovate-1 \
    --scopes write:repository,write:issue,read:user,read:organization --raw > /dev/shm/renovate-token'
ssh bastion 'cat /dev/shm/renovate-token' | tr -d '\n' | grep -E '^[0-9a-f]{40}$' | jaq -R . |
  sops set --value-stdin secrets/hosts/bastion.yaml '["renovate"]["forgejo-token"]' &&
  ssh bastion 'rm /dev/shm/renovate-token'
```

The `projects` runner's secret starts with the 16 public characters its `uuid` was derived from:

```sh
{ printf d43206fa040c18f2; openssl rand -hex 12 | tr -d '\n'; } | jaq -R . |
  sops set --value-stdin secrets/hosts/bastion.yaml '["forgejo"]["runner-projects"]'
```

## The agents account

The agents guest works on the forge as `agents`, a restricted, non-admin local user that
[agents.nix](../../../modules/guests/agents.nix) creates in Forgejo's `preStart` when it is missing, with a
random password nobody keeps: it is a restricted user, so with its token it sees and writes only the repositories it is a collaborator on, and reads other public ones only anonymously; it signs in
with `agents/forgejo-token` alone ([guests: agents](../guests/agents.md)). The operator mints that
token and adds `agents` as a Write collaborator on each repository it works on. From thinkpad, the
token goes from bastion into sops without being shown, in two steps: sudo needs the terminal `-t`
gives, and a terminal's output, sudo's prompt included, would reach the pipe, so the first writes
the token to a file in bastion's memory, the second reads it into sops and deletes it only once
sops has written it. A token name can be
used once; pick a new one to replace a token, then delete the old one.

```sh
ssh -t bastion 'umask 077; f=$(systemctl show -p ExecStart --value forgejo | grep -o "/nix/store/[^ ;]*/bin/forgejo" | head -n1)
  sudo -u forgejo env FORGEJO_WORK_DIR=/srv/forgejo FORGEJO_CUSTOM=/srv/forgejo/custom "$f" admin user generate-access-token \
    --username agents --token-name NAME --scopes write:repository,write:issue,read:user --raw > /dev/shm/agents-token.new &&
  mv /dev/shm/agents-token.new /dev/shm/agents-token'
ssh bastion 'cat /dev/shm/agents-token' | tr -d '\n' | grep -E '^[0-9a-f]{40}$' | jaq -R . |
  sops set --value-stdin secrets/hosts/bastion.yaml '["agents"]["forgejo-token"]' &&
  ssh bastion 'rm /dev/shm/agents-token'
```

## Protection and settings

`forgejo-config` applies what the forge's own settings would otherwise hold, a minute after boot or
after a deploy that changes it or its secrets, and hourly, from its timer, so a failure raises the unit-failure alert without failing a
deploy: it mints a token for the operator with the CLI, uses it on the API, revokes it on exit, and
sweeps any `config-` token a killed run left, so no admin token is kept. It sets the branch protection of every repository in `protections` in
[forgejo.nix](../../../modules/services/forgejo.nix), deleting any other rule there, the agents module's part (`agents` restricted,
non-admin and unable to create repositories, and every `agents` token older than the one in
`agents/forgejo-token` revoked, so a token minted for a rotation survives until its deploy) and the
`CLAUDE_CODE_OAUTH_TOKEN`, `AGENTS_FORGEJO_TOKEN` and `UPDATE_GITHUB_TOKEN` Actions secrets from `agents/claude-token`, `agents/forgejo-token` and `agents/github-token`. It keeps the push mirror that
copies `main`, and only `main`, to GitHub on every merge and every 8 hours: it recreates the
mirror (the new one first, then the old ones deleted) and asks for a sync when not exactly one points at GitHub, when that one's branch filter or sync
on commit differ from the module's, or when the declared settings or `forgejo/github-mirror-token`,
the operator's fine-grained GitHub token, which Forgejo never returns, change from what
`/srv/forgejo/github-mirror.sha256` records once Forgejo has accepted that request. The sync itself runs later, so a push
GitHub refuses is not retried by the next run; its error shows only in the mirror settings. Forgejo pushes it with `git push -f --mirror` and refspecs
for `main` and tags alone, so a commit made on GitHub's `main` is lost at the next sync, and every
other GitHub branch and every tag the forge lacks are deleted; GitHub's rulesets must let the token's account
force-push `main` and delete branches, or the sync fails after updating `main`, and the GitHub repository keeps Actions, Issues, Wiki, Projects and Dependabot off and must never be archived, which refuses every push. It also keeps `marcos/infra` private on the forge, GitHub's copy being the public one. A public repository, its accounts and Actions logs are
readable without a session or token by whoever reaches the forge, which only the LAN proxy serves
(the LAN and the tailnet), so the flake can pin a public repository on it like a GitHub one; a
private one, `marcos/infra` and its CI logs included, still needs a token. A repository created in the web form starts private (`DEFAULT_PRIVATE`), one created through the
API does not unless the request says so, and the explore pages still need a session; the API's
user and repository search may list accounts and public repositories without one.

The forge is primary and nobody pushes `main` directly, the operator included: it changes only by
merging a pull request, which only the operator may merge, once `check` and `review` pass on its
head. The branch need not be up to date with `main`, so those checks ran on the head, not on what the merge produces;
`check` runs again on `main` after every merge, and a failure there opens an issue as `agents`, which
closes once `main` passes again. Agents, the `agents` account included, push branches and open pull requests but cannot
merge. `check` runs from the workflow file at the pull request's head, so on a pull request that changes `.forgejo/` its green status proves nothing: the operator reads those files before merging. `review` runs `main`'s copy (above). The status names are Forgejo's `WORKFLOW / JOB (EVENT)`.
