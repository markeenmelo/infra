# Garage

[garage.nix](../../../modules/services/garage.nix) runs Garage, an S3-compatible object store, on bastion
as the single home of the fleet's binary cache: build outputs go to its `nix-cache` bucket, so a
host's own store holds only what it runs. Its data lives on `scratch/garage`, an SSD, so builds do not keep `tank`'s disks awake, and its metadata on
`apps/garage` (declared in [data.nix](../../../modules/hosts/bastion/data.nix)), both
outside the backups and the snapshots, since every object can be built again. The bucket's quota
(`quota` in garage.nix) refuses uploads past 180 GB, and a slightly larger ZFS quota on `scratch/garage`, set by hand and
not declared ([bastion](../hosts/bastion.md)), leaves Frigate its own quota on the pool even then. The metadata dataset holds
16K records, also set by hand, since Garage's LMDB file is rewritten in 4K pages. It runs as the
`garage` user with a pinned uid, the owner of both datasets.

The S3 API listens on every interface and the firewall admits it only on `tailscale0`; RPC stays
on loopback, and the admin HTTP API is off. Every request needs a credential: the RPC secret
or an S3 key. Their secrets, `garage/rpc-secret`, `garage/niks3-key-id` and
`garage/niks3-key-secret` in `secrets/hosts/bastion.yaml`, reach the units through `LoadCredential`
and Garage's `GARAGE_*_FILE` variables, with `GARAGE_ALLOW_WORLD_READABLE_SECRETS` set because systemd hands
credentials over as mode 0440 in a directory only the unit can read, which Garage's owner-only check
refuses ([niks3](niks3.md) loads the same two keys as credentials). `garage-bucket` lays the one node out when the layout has no role,
then creates the bucket and imports the bucket's key through `garage json-api`, which calls the admin endpoints over RPC with the payload on stdin, so the key never appears
on a command line; each run after that finds them in place. The datasets mount under
`/var/cache/garage`, not `/var/lib/garage`, where nixpkgs' module would make it a state directory that
systemd chowns through the whole cache at every start, since the rolled-back root recreates it
owned by root; the unit instead chowns the two mount roots as root before it starts, once its
required mounts are up. Rotating the bucket's key, Garage's only one, means a new `garage/niks3-key-id` with its secret, since Garage can change
neither a key's secret nor reuse a deleted id: the rerun `garage-bucket` imports the new key, grants it
the bucket, then deletes the old one, and fails on a new secret under the old id; the RPC secret restarts Garage.
