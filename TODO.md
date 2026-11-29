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
- **Circus:** agents on beast, thinkpad and inspiron with the runner and the server on the tailnet, every host substituting from `/nix-cache/`, the dashboard behind Authelia OIDC, then GitHub commit status in place of the `linux` job, then retiring the builders' Harmonia caches and keeping only each host's running system in its store.
- **ncro:** route every host's substitution through it, the thinkpad first.
- **evix and cade:** evaluate each.
- **Stable servers:** once NixOS 26.11 is released and Home Manager has a `release-26.11` branch, bastion and edge follow a `nixpkgs-stable` pin on `nixos-26.11`, their guests and Home Manager with them, while the workstations and inspiron stay on unstable; the nix skill's one-nixpkgs rule changes with it.
- **Warning-free evaluation:** bastion still warns that its guests set no `microvm.vsock.cid`, which blocks `abort-on-warn`; decide between setting it (the guest then reports readiness to the host's systemd, a rule the guests skill forbids), a tack patch on microvm.nix (every machine that evaluates, CI included, then runs `tack materialize` first) and a fix upstream.
