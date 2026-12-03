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
  - The OIDC CLI runs only when the authentication source's settings or secret change, narrowing
    the `shortcut:` in [forgejo.nix](modules/forgejo.nix), since Forgejo has no API for it; once
    Forgejo is primary, decide whether the operator keeps pushing `dev` and `main` directly.
  - vulnix on the forge, with a runner on edge for its aarch64 leg and a tailnet grant from edge
    to the forge.
  - Gate owned paths on `dev` when the forge becomes primary and the operator stops pushing
    there: `protected_file_patterns` derived from CODEOWNERS (`dir/**`, an owner-less subdirectory
    carved out with `{..,[!x]**}` alternatives, since `unprotected_file_patterns` exempts pushes
    only), merged by the operator with `force_merge`. Proven on Forgejo 17.0.2: the author can
    remove a CODEOWNERS request and merge, protected patterns refuse that merge to a non-admin even
    with `force_merge`, and an instance admin's `force_merge` merges despite `apply_to_admins`;
    they also refuse any direct push that changes such a path, admins included.
  - Primary: prebuild reading the forge or folded into a CI job on `main`, the forge's `check`
    proving a skipped `linux` passes `main`'s protection for a Markdown-only promotion, and
    CLAUDE.md, the skills, README and the pull request template rewritten around Forgejo and `tea`.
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
