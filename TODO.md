# To do

Work the operator wants done. An item leaves this file in the pull request that finishes it.

- **Personal project deployments:** automated deployment of personal projects, in the manner of
  Dokploy or Coolify.
- **Automatic server deploys:** servers deploy without the operator running the command.
- **Forgejo OIDC source:** the OIDC CLI runs only when the authentication source's settings or
  secret change, narrowing the `shortcut:` in [forgejo.nix](modules/forgejo.nix), since Forgejo
  has no API for it.
- **Workstation ricing:** a better look on the workstations.
- **Secrets:** better handling of secrets, possibly kept in a private repository.
- **Cleanup:** simplify the code for clarity and reuse.
- **MongoDB environment:** a devenv/tack environment with MongoDB.
- **nixos-core:** re-evaluate adopting it; it cannot run beside the etc overlay and userborn.
- **Activation without Perl:** once the `storage-userborn-migration` check passes, `storage` turns
  on the `/etc` overlay and userborn for every host, replacing edge's own lines. Each host moves
  with `deploy HOST --boot` and a reboot, never a live switch, in the order inspiron, thinkpad,
  beast, bastion; after each, a password login and `sudo` are checked. The agents guest follows
  later.
- **nixos-init:** after userborn, `system.nixos-init.enable` replaces activation scripts, which it
  ignores. First move `generate-age-key` ([secrets.nix](modules/secrets.nix)) and the `dix` diff
  ([deploy.nix](modules/deploy.nix)) into systemd units, and settle microvm.nix's
  `microvm-update-check` on bastion.
- **zram on inspiron:** `zramSwap.enable`, as the desktop role sets it.
- **rustic:** evaluate replacing restic once a NixOS module for it exists ([NixOS/nixpkgs#373042](https://github.com/NixOS/nixpkgs/pull/373042)); it is no drop-in package for `services.restic` (no `unlock`, `--files-from`, `--exclude-file` or `--retry-lock`, and it reads `RUSTIC_*`, not `RESTIC_*`), and upstream ships no flake.
- **evix and cade:** evaluate each.
- **Stable servers:** once NixOS 26.11 is released and Home Manager has a `release-26.11` branch, bastion and edge follow a `nixpkgs-stable` pin on `nixos-26.11`, their guests and Home Manager with them, while the workstations and inspiron stay on unstable; the nix skill's one-nixpkgs rule changes with it.
- **Warning-free evaluation:** bastion still warns that its guests set no `microvm.vsock.cid`, which blocks `abort-on-warn`; decide between setting it (the guest then reports readiness to the host's systemd, a rule the guests skill forbids), a tack patch on microvm.nix (every machine that evaluates, CI included, then runs `tack materialize` first) and a fix upstream.
- **Personal apps:** find self-hosted apps with a NixOS module or a nixpkgs package, then add them to bastion behind the LAN proxy: diet (weight loss and meal tracking), and planning and tracking workouts.
