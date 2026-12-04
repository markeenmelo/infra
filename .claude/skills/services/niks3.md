# niks3

[niks3.nix](../../../modules/niks3.nix) runs niks3 on bastion, the write path and the reader of
the fleet's binary cache in [Garage](garage.md)'s `nix-cache` bucket. A builder asks it for an
upload, gets presigned URLs and puts the NARs straight into Garage; niks3 signs each narinfo with
`niks3/sign-key`, records the closure in its PostgreSQL database (`niks3`, dumped by the backups
like the others) and, once a day, deletes from the bucket what no upload of the last 30 days
still references (`services.niks3.gc`). Garage's bucket quota stays the hard cap.

Bastion's `builder` imports `niks3-upload`: Nix's post-build hook hands
each finished build to a small daemon. It needs ordinary Nix daemon access to register a GC root
before queueing the path on disk. It then uploads the closure asynchronously with the bearer token. That hook is built
from the pin's source, since the module overrides an argument only upstream's package takes. Every
host that imports `cache-client`, `remote-builds` or `builder` reads the cache (`niks3-cache`) and trusts
`bastion-niks3-1`, ahead of cache.nixos.org (priority 30 against its 40), so a path both hold,
which prebuild's whole-closure pushes make most of nixpkgs', comes from bastion; away from home that
runs at the home uplink's speed. The tailnet policy grants the cache and Garage
ports to the admin clients and the kiosk. A builder that uploads is trusted by every host that
reads, bastion included, and the priority extends that trust to paths cache.nixos.org and the
priority-50 caches in [base.nix](../../../modules/base.nix) also hold: a leaked `niks3/api-token`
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

[prebuild.nix](../../../modules/prebuild.nix) fills the cache ahead of a deploy: every ten minutes
bastion asks the forge for `main`'s commit, anonymously since `marcos/infra` is public there
([services: forgejo](forgejo.md)), and, when it is new, builds every x86_64 host's system
from it as the unprivileged `prebuild` account, evaluating at low CPU and disk priority; the builds themselves run in bastion's daemon at its normal priority. Temporary GC roots
keep the systems available while the service publishes their closures, including outputs already
in the store. It reads the existing upload token through a systemd credential. Only an acknowledged
push of every target records the commit. The same revision is republished weekly to renew its
cache retention. A failed build or push, or a run cut off by the six-hour timeout, fails the unit and marks the commit; every tick that skips it fails too (a reboot or a deploy that stops a run marks nothing), so the unit-failure alert holds; the commit is retried a day later or as soon as `main` moves, so it is not rebuilt every ten minutes.
