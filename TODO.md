# To do

Work the operator wants done. An item leaves this file in the pull request that finishes it.

- **Checks:** a pull request that changes a host still builds what cache.nixos.org lacks from
  source, since it may not read bastion's cache; make that fast, since `linux` gates every promotion to `main`
  ([CLAUDE.md](CLAUDE.md#branches-and-pull-requests)), and improve the checks themselves.
- **Sandboxes:** tighten the isolation of apps and services, choosing per service between systemd
  sandboxing and a MicroVM.
- **Private runners:** run CI on runners of the fleet's own.
- **Personal project deployments:** automated deployment of personal projects, in the manner of
  Dokploy or Coolify.
- **pr-agent:** run it as a pull request reviewer on the ChatGPT Plus subscription.
- **Automatic server deploys:** servers deploy without the operator running the command.
- **Personal Git instance:** maybe.
- **Workstation ricing:** a better look on the workstations.
- **Secrets:** better handling of secrets, possibly kept in a private repository.
- **Cleanup:** simplify the code for clarity and reuse.
- **MongoDB environment:** a devenv/tack environment with MongoDB.
- **nixos-core:** re-evaluate adopting it; it cannot run beside the etc overlay and userborn.
- **Rust replacements:** perlless and nixos-init on every host.
- **rustic:** evaluate replacing restic once a NixOS module for it exists ([NixOS/nixpkgs#373042](https://github.com/NixOS/nixpkgs/pull/373042)); it is no drop-in package for `services.restic` (no `unlock`, `--files-from`, `--exclude-file` or `--retry-lock`, and it reads `RUSTIC_*`, not `RESTIC_*`), and upstream ships no flake.
- **Binary cache:** retire bastion's Harmonia cache once niks3 has served deploys.
- **evix and cade:** evaluate each.
- **Stable servers:** once NixOS 26.11 is released and Home Manager has a `release-26.11` branch, bastion and edge follow a `nixpkgs-stable` pin on `nixos-26.11`, their guests and Home Manager with them, while the workstations and inspiron stay on unstable; the nix skill's one-nixpkgs rule changes with it.
- **Warning-free evaluation:** bastion still warns that its guests set no `microvm.vsock.cid`, which blocks `abort-on-warn`; decide between setting it (the guest then reports readiness to the host's systemd, a rule the guests skill forbids), a tack patch on microvm.nix (every machine that evaluates, CI included, then runs `tack materialize` first) and a fix upstream.
- **Local model API key:** beast's model server asks for no credential and answers any web origin; give it `api-key-file` from sops and hand the key to pi in the agents guest and on the workstations.
- **Vault tidy-up with the local model:** organize the Bitwarden vault with beast's local model from an agent jail with no network but a path to the model alone (the address filter is by address, so loopback as a whole would expose every local service), which refuses hosted models, uses the `bw` CLI with a session unlocked for that run, and never binds the Bitwarden SSH agent socket.
- **Claude Code in the workstations' jail:** `agent` runs pi on the local model only; Claude Code joins it once a `claude setup-token` for the workstations is in sops, with its permission prompts kept on.
- **Personal apps:** find self-hosted apps with a NixOS module or a nixpkgs package, then add them to bastion behind the LAN proxy: job search tracking, building and tailoring a resume, diet (weight loss and meal tracking), and planning and tracking workouts.
