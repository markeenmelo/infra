# niks3

[niks3.nix](../../../modules/services/niks3.nix) runs niks3 on bastion, the write path and the reader of
the fleet's binary cache in [Garage](garage.md)'s `nix-cache` bucket. A builder asks it for an
upload, gets presigned URLs and puts the NARs straight into Garage; niks3 signs each narinfo with
`niks3/sign-key`, records the closure in its PostgreSQL database (`niks3`, which the backups skip
like the bucket: the cache rebuilds from the builds) and, once a day, deletes from the bucket what no upload of the last 5 days
still references (`services.niks3.gc`). Garage's bucket quota stays the hard cap.
The hook asks niks3 to check the bucket before skipping a path the database calls present
(`verifyS3Integrity`), so a wiped bucket or a database restored ahead of it refills on the next builds.

Bastion's `builder` imports `niks3-upload`: Nix's post-build hook hands
each finished build to a small daemon. It needs ordinary Nix daemon access to register a GC root
before queueing the path on disk, in `/var/lib/private/niks3-hook` (persisted, so a reboot keeps
the queue). It then uploads the closure asynchronously with the bearer token. That hook is built
from the pin's source, since the module overrides an argument only upstream's package takes. Every
host that imports `niks3-cache`, `remote-builds` or `builder` reads the cache and trusts
`bastion-niks3-1`, ahead of cache.nixos.org (priority 30 against its 40), so a path both hold
comes from bastion; away from home that
runs at the home uplink's speed. The tailnet policy grants the cache and Garage
ports to the admin clients, inspiron and surface. A builder that uploads is trusted by every host that
reads, bastion included, and the priority extends that trust to paths cache.nixos.org and the
priority-50 caches beside it in [niks3.nix](../../../modules/services/niks3.nix) also hold: a leaked `niks3/api-token`
or a compromised builder can shadow them, not only fill gaps. That is the price of local speed; a
priority above 50 narrows it to paths the others miss or cannot serve.

The bucket is private, so hosts read the cache through niks3 (`readProxy`): it answers the
narinfo itself and redirects each NAR to a Garage URL presigned for 15 minutes, which anyone
holding it can fetch until it expires. It listens on every interface, admitted only on
`tailscale0` (`fleet.nixCachePort`). Uploading needs the bearer token `niks3/api-token`, at least
36 characters; reading needs none. Its S3 credentials are Garage's key for the bucket, the
same sops keys Garage imports (`garage/niks3-key-id`, `garage/niks3-key-secret`). All four secrets
stay root-owned and reach the server and the garbage-collection unit through `LoadCredential`, bound
at `/run/niks3-credentials`, since the upstream module takes plain file paths.

The module comes from the `niks3` tack pin, a source pin that follows release tags; the binaries
are nixpkgs' `niks3`, which cache.nixos.org serves, so the two can differ by a release. A flag the
module passes that the binary lacks stops the unit at start, and the deploy rolls back.
