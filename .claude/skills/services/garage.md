# Garage

[garage.nix](../../../modules/garage.nix) runs Garage, an S3-compatible object store, on bastion
as the single home of the fleet's binary cache: build outputs go to its `nix-cache` bucket, so a
host's own store holds only what it runs. Its data lives on `tank/garage` and its metadata on
`apps/garage-meta` (declared in [data.nix](../../../modules/hosts/bastion/data.nix)), both
outside the backups and the snapshots, since every object can be built again. It runs as the
`garage` user with a pinned uid, the owner of both datasets.

The S3 API listens on every interface and the firewall admits it only on `tailscale0`; RPC and
the admin API stay on loopback. Every request needs a credential: the RPC secret, the admin token,
or an S3 key. Their secrets, `garage/rpc-secret`, `garage/admin-token`, `garage/circus-key-id` and
`garage/circus-key-secret` in `secrets/hosts/bastion.yaml`, reach the units through `LoadCredential`
and Garage's `GARAGE_*_FILE` variables. `garage-bucket` lays the one node out at its first start,
then creates the bucket and imports Circus's key through the admin API, so the key never appears
on a command line; each run after that finds them in place.
