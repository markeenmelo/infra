# To do

Work the operator wants done. An item leaves this file in the pull request that finishes it.

- **Personal project deployments:** automated deployment of personal projects, in the manner of
  Dokploy or Coolify.
- **Automatic server deploys:** servers deploy without the operator running the command.
- **Secrets:** better handling of secrets, possibly kept in a private repository, and each
  `sops.secrets` entry named after its sops key, which moves its `/run/secrets` path and needs a
  deploy plan.
- **rustic:** evaluate replacing restic once a NixOS module for it exists ([NixOS/nixpkgs#373042](https://github.com/NixOS/nixpkgs/pull/373042)); it is no drop-in package for `services.restic` (no `unlock`, `--files-from`, `--exclude-file` or `--retry-lock`, and it reads `RUSTIC_*`, not `RESTIC_*`), and upstream ships no flake.
- **Warning-free evaluation:** bastion still warns that its guests set no `microvm.vsock.cid`, which blocks `abort-on-warn`. Setting the cid is out: the guest would then report readiness to the host's systemd, which the guests skill forbids, and microvm.nix#637 shows the host can drop that message and restart a guest that booted fine. Wait for microvm.nix#648, which adds `microvm.vsock.warnOnMissingCid`; once a pin update brings it, set it to `false` and turn on `abort-on-warn`.
