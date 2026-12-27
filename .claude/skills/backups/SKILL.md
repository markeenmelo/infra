---
name: backups
description: "bastion's backups: the nightly restic runs to the USB disk and to pCloud, the ZFS and /persist snapshots it reads from, the PostgreSQL dumps and the two monthly drills. Use before touching modules/backups.nix or the /mnt/backup mount, adding a dataset that holds data worth keeping, restoring anything, or rotating the restic password."
---

# Backups

[backups.nix](../../../modules/backups.nix) backs bastion up nightly with restic to the USB disk at
`/mnt/backup` ([data.nix](../../../modules/hosts/bastion/data.nix)) and then to pCloud; the module
holds the times, roots, exclusions, retention and two monthly drills. `restic-drill-usb` reads a
twelfth of the USB repository's data. `restic-drill-postgresql` takes each database's dump from the
latest snapshot (the last good one, `.prev`, when that one is missing) and loads it into an empty
PostgreSQL of its own, in a private `/var/tmp` that systemd deletes when the unit stops; it cannot
reach the live server. It fails on an SQL error, a dump cut short or a database without rows. It
loads as a superuser and starts no app, so the owners and grants in the steps below, and restoring
files, stay untested. `/srv/media` is outside the roots by
design. Retention groups by host only
(`--group-by host`), so snapshots from older backup paths age out too. Before each run it dumps
PostgreSQL (all but the databases `backups.nix` lists as regenerable: logs and the cache index) and snapshots the ZFS roots and `/persist`, and restic reads those snapshots, so each
dataset is consistent and no app stops. The dumps finish before the snapshots, so an app writing in between
(an Immich upload) can leave its database and files a moment apart; Immich's own repair jobs
reconcile that after a restore. Every path the install carries (`fleet.carry`, [operating: deploy](../operating/deploy.md)) stays out, so a restore does not bring
back a host's keys. The hermes guest's `state.img` is the exception: it holds that guest's tailnet node and
sign-ins, and it is copied while the guest runs, so it restores as after a power cut, and only with the guest stopped.

The repositories open with `backups/restic-password`. bastion reaches pCloud directly with
`backups/rclone-pcloud`, a full rclone config, so a compromised bastion can delete the off-site
copies too; the operator accepted that over an append-only proxy on another host. Restore as root on bastion
with the `restic-usb` and `restic-pcloud` wrappers nixpkgs' restic module installs, which carry each
repository, password and rclone config.

## Restoring

Files are stored under the snapshot each run reads, not their live path:
`<root>/.zfs/snapshot/restic-<repo>/…` for each dataset in `roots` in backups.nix (`/srv` itself,
which holds the database dumps, and the microvm state among them) and `/persist/.restic-<repo>/…`
(`restic-usb ls latest` lists them). Restore a subtree by naming that prefix, so it lands back where it lives, with the
service stopped:

    restic-usb restore latest:/srv/immich/.zfs/snapshot/restic-usb --target /srv/immich
    restic-usb restore latest:/persist/.restic-usb/var/lib/private/mealie --target /persist/var/lib/private/mealie

and add `--include PATH` for single files. A plain `restore latest --target /` writes into the
read-only snapshot paths instead. A restore overwrites what the snapshot holds and keeps files
created since; add `--delete`, after a `--dry-run -vv`, to return the tree to the snapshot exactly, as
Immich's and OpenCloud's files must when their database is restored too.
`latest` is the newest snapshot, including one a failed run left: a run that cannot read a file
still records a snapshot without it. After a failed or alerting backup, find the file with
`restic-usb find PATH` or pick a run from `restic-usb snapshots`, and name `ID:PREFIX` in place of
`latest:PREFIX`. `--delete` removes what
the backup never held as well: pass an `--exclude` for each path backups.nix excludes under the
target (Immich's `library/thumbs` and `library/encoded-video`) and for each child dataset, which
is empty in its parent's snapshot, and check that the dry run deletes none of them.

A database comes back from its dump in `/srv/backups/postgresql` (restored from the `/srv` root
first when the live copy is gone), not from a restored data directory. The dumps carry no owners or grants (`pgdumpOptions` in backups.nix), so load them as the
role that owned the tables, which then owns every table again. Several owners have no Unix account to
log in as (a `DynamicUser` service's, the `tofu` role), so switch role inside a superuser session:

    zcat /srv/backups/postgresql/DB.sql.gz | tail -n 20 | grep -q 'PostgreSQL database dump complete'
    sudo -u postgres psql -Atc "SELECT pg_get_userbyid(datdba) FROM pg_database WHERE datname='DB'"
    sudo -u postgres psql -d DB -Atc "SELECT DISTINCT tableowner FROM pg_tables WHERE schemaname NOT IN ('pg_catalog','information_schema')"
    systemctl stop <the app's units>
    sudo -u postgres dropdb DB
    sudo -u postgres createdb -O DBOWNER DB
    # only when DBOWNER and OWNER differ:
    sudo -u postgres psql -d DB -c 'GRANT CREATE ON SCHEMA public TO "OWNER"; GRANT CREATE ON DATABASE "DB" TO "OWNER"'
    # only for Immich:
    sudo -u postgres psql -d immich -f "$(systemctl show -p ExecStartPost postgresql-setup | grep -o '/nix/store/[^ ;]*-immich-pgvectors-setup.sql')"
    set -o pipefail
    { echo 'SET ROLE "OWNER";'; zcat /srv/backups/postgresql/DB.sql.gz | grep -v '^COMMENT ON EXTENSION'; } \
      | sudo -u postgres psql -v ON_ERROR_STOP=1 DB && echo loaded
    systemctl start <the app's units>

The first line is `restic-drill-postgresql`'s completeness test: when it fails, the last dump failed and
`DB.prev.sql.gz` holds the one before, so use that file throughout. The second prints DBOWNER and
the third OWNER, the tables' owner; read both before the drop. When the database is already gone,
take OWNER from the module's `ensureUsers` or its service's user; DBOWNER is that role where
`ensureDBOwnership` is set and `postgres` otherwise. More than one table owner means the dump must
be split by owner, which these steps do not cover.

The database is created by hand because restarting `postgresql-setup`, which
`postgresql.target` requires, restarts every app that requires the target, Authelia among them.
Where a module creates the database without `ensureDBOwnership` (as SparkyFitness's does), it
stays `postgres`'s while the app's role owns the tables; since PostgreSQL 15 only the owner of
`public` may create in it, so the grant gives back what the app's setup granted the first time and
the dump does not carry. No restore has yet tested that path. Immich's extensions need a
superuser, so its step runs the SQL its module adds to `postgresql-setup`, and the dump's
`CREATE EXTENSION IF NOT EXISTS` then finds them. The extension comments are dropped from the
load because only the extensions' owner may set them. psql stops at the first error, so `loaded`
means every statement ran; anything else leaves a partial database: drop it, fix the cause and
load again.
SparkyFitness also has an app role whose grants
the dump drops; its `sparkyfitness-db-init` unit runs before it starts, and nobody has yet checked that it grants them
again.
