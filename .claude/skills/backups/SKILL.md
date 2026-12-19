---
name: backups
description: "bastion's backups: the nightly restic runs to the USB disk and to pCloud, the ZFS and /persist snapshots it reads from, the PostgreSQL dumps and the monthly restore drill. Use before touching modules/backups.nix or the /mnt/backup mount, adding a dataset that holds data worth keeping, restoring anything, or rotating the restic password."
---

# Backups

[backups.nix](../../../modules/backups.nix) backs bastion up nightly with restic to the USB disk at
`/mnt/backup` ([data.nix](../../../modules/hosts/bastion/data.nix)) and then to pCloud; the module
holds the times, roots, exclusions, retention and the monthly drill. Retention groups by host only
(`--group-by host`), so snapshots from older backup paths age out too. Before each run it dumps
PostgreSQL (all but the databases `backups.nix` lists as regenerable: logs and the cache index) and snapshots the ZFS roots and `/persist`, and restic reads those snapshots, so each
dataset is consistent and no app stops. The dumps finish before the snapshots, so an app writing in between
(an Immich upload) can leave its database and files a moment apart; Immich's own repair jobs
reconcile that after a restore. Every path the install carries (`fleet.carry`: the SSH host key,
the sops age key, `/persist/zfs`, sbctl, the tailnet nodes) stays out, so a restore does not bring
back a host's keys. The hermes guest's `state.img` is the exception: it holds that guest's tailnet node and
sign-ins, and it is copied while the guest runs, so it restores as after a power cut, and only with the guest stopped.

The repositories open with `backups/restic-password`. bastion reaches pCloud directly with
`backups/rclone-pcloud`, a full rclone config, so a compromised bastion can delete the off-site
copies too; the operator accepted that over an append-only proxy on another host. Restore with
`restic -r /mnt/backup/restic snapshots` and `restic restore`, run as root on bastion; for
pCloud, `-r rclone:pcloud:bastion/restic` with `RCLONE_CONFIG` pointing at that secret.
