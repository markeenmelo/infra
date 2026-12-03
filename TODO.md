# To do

Work the operator wants done. An item leaves this file in the pull request that finishes it.

- **Sandboxes:** tighten the isolation of apps and services, choosing per service between systemd
  sandboxing and a MicroVM.
- **Personal project deployments:** automated deployment of personal projects, in the manner of
  Dokploy or Coolify.
- **pr-agent:** run it as a pull request reviewer on the ChatGPT Plus subscription.
- **Automatic server deploys:** servers deploy without the operator running the command.
- **Forgejo on bastion:** the primary forge, reached from the tailnet and the LAN only, with GitHub
  kept as a mirror of `main`. Stacked pull requests:
  - Branch protection, applied from the module through the API with an admin token in sops, in
    place of the GitHub rulesets; the OIDC CLI runs only when the source's settings or secret change, narrowing the
    `shortcut:` in [forgejo.nix](modules/forgejo.nix), since Forgejo has no API for it; the token also reconciles the `agents` account as
    restricted and non-admin, and revokes the orphaned `agents` token; `main` takes no push,
    merges only by the operator after the operator's approval, dismisses stale approvals and
    requires `guard`, `eval`, `linux` and `claude-code`; `dev` takes no push and requires `guard`,
    `eval` and `claude-code`; both bind admins. Prove that CODEOWNERS requests the operator's
    review and `block_on_official_review_requests` holds the merge, or fall back to
    `protected_file_patterns`.
  - CI: `services.gitea-actions-runner` on bastion's host label, the workflows moved to
    `.forgejo/workflows/` without the steps a fresh GitHub machine needs (Nix install, KVM rule,
    tailnet fetch, the base-commit derivation diff), and the review run as `claude -p` posting
    through the Forgejo reviews API, since claude-code-action is GitHub-only. Anyone who can push
    runs code on bastion as the runner and can read the secrets of jobs that share it, an accepted
    risk. Prove `concurrency`, `pull_request_target`, `timeout-minutes` and `needs`/`outputs`;
    decide vulnix's aarch64 leg.
  - Primary: the agents guest on a Forgejo token with a tailnet grant to the forge, prebuild
    reading the forge or folded into a CI job on `main`, and CLAUDE.md, the skills, README and
    the pull request template rewritten around Forgejo.
- **GitHub cutover:** once Forgejo is primary, GitHub keeps `main` alone:
  - a Forgejo push mirror with branch filter `main`, sync on commit, and a fine-grained token
    with Contents write on `infra` alone;
  - delete `.github/` and CODEOWNERS (the App's token cannot push workflows; the operator pushes
    the commit);
  - turn off Actions, Issues, Wiki, Projects and Dependabot; replace the rulesets with one that
    lets only the mirror push `main`; delete `dev`; never archive, which rejects the mirror's
    pushes;
  - uninstall the GitHub App and drop `githubAppId`, `gh-token` and the `gh` wrapper from
    `modules/agents.nix`;
  - repoint `acls_external_link` in `opentofu/tailscale/main.tf` if the forge becomes the
    reference; `modules/github-token.nix` stays for the `github:` inputs.
- **Workstation ricing:** a better look on the workstations.
- **Secrets:** better handling of secrets, possibly kept in a private repository.
- **Cleanup:** simplify the code for clarity and reuse.
- **MongoDB environment:** a devenv/tack environment with MongoDB.
- **nixos-core:** re-evaluate adopting it; it cannot run beside the etc overlay and userborn.
- **Rust replacements:** perlless and nixos-init on every host.
- **rustic:** evaluate replacing restic once a NixOS module for it exists ([NixOS/nixpkgs#373042](https://github.com/NixOS/nixpkgs/pull/373042)); it is no drop-in package for `services.restic` (no `unlock`, `--files-from`, `--exclude-file` or `--retry-lock`, and it reads `RUSTIC_*`, not `RESTIC_*`), and upstream ships no flake.
- **evix and cade:** evaluate each.
- **Stable servers:** once NixOS 26.11 is released and Home Manager has a `release-26.11` branch, bastion and edge follow a `nixpkgs-stable` pin on `nixos-26.11`, their guests and Home Manager with them, while the workstations and inspiron stay on unstable; the nix skill's one-nixpkgs rule changes with it.
- **Warning-free evaluation:** bastion still warns that its guests set no `microvm.vsock.cid`, which blocks `abort-on-warn`; decide between setting it (the guest then reports readiness to the host's systemd, a rule the guests skill forbids), a tack patch on microvm.nix (every machine that evaluates, CI included, then runs `tack materialize` first) and a fix upstream.
- **Local model API key:** beast's model server asks for no credential and answers any web origin; give it `api-key-file` from sops and hand the key to pi in the agents guest and on the workstations.
- **Vault tidy-up with the local model:** organize the Bitwarden vault with beast's local model from an agent jail with no network but a path to the model alone (the address filter is by address, so loopback as a whole would expose every local service), which refuses hosted models, uses the `bw` CLI with a session unlocked for that run, and never binds the Bitwarden SSH agent socket.
- **Personal apps:** find self-hosted apps with a NixOS module or a nixpkgs package, then add them to bastion behind the LAN proxy: building and tailoring a resume, diet (weight loss and meal tracking), and planning and tracking workouts.
- **JobOps:** replace JobSync if it falls short ([Job-Ops](https://github.com/Dakheera47/Job-Ops)). It searches LinkedIn, Indeed, Glassdoor and Adzuna, rewrites the resume for each job and takes an OpenAI-compatible model. Scraping those boards breaks their terms of service and brings in ghost and stale listings.
- **Reactive Resume:** resume builder ([Reactive-Resume](https://github.com/AmruthPillai/Reactive-Resume)); JobOps exports its tailored resumes through it.
