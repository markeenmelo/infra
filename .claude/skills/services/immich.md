# Immich

[immich.nix](../../../modules/services/immich.nix) serves the library at `photos.` through the LAN proxy;
it is not `public`, and its `denied` list keeps the admin API off the public listener should it be
published ([proxy skill](../proxy/SKILL.md)). Sign-in is only through Authelia ([identity](identity.md)):
password login and first-admin setup are off, and `autoRegister` is off, so a person signs in
only once an Immich admin has created their user with the same email. The `immich-HOST` check parses
the settings with Immich's own schema and fails if setup is still offered.

Originals and encoded video live on `tank/immich` at `/srv/immich/library`. Thumbnails, many small files the timeline
reads at random, live on `apps/immich-thumbs` (NVMe), outside the snapshots and the backups since Immich can generate them again; its ZFS quota, set by hand, keeps them from
filling the pool PostgreSQL shares. The server refuses to start without both mounts, or on a thumbnails folder with no `.immich` file, which a recreated dataset needs first, owned by `immich`; the `immich` uid and gid are pinned to the ids that
own the dataset, since a reinstall would otherwise allocate new ones. The database is `immich` in the shared PostgreSQL, with the VectorChord extension
the upstream module adds to the cluster; the nightly PostgreSQL dumps include it, and a monthly drill loads them ([backups skill](../backups/SKILL.md)).

Immich's checksum check reads every original. It runs monthly rather than at its nightly default, since ZFS scrubs already
catch corruption on disk, and may take four hours, since a full pass fills the default one and a run cut short leaves the
rest to the next month.

Smart search runs on the iGPU through OpenVINO. Its model is declared because Immich keeps the old default on an
existing library, and the declared settings win over the database. Changing it empties the search index, so run
Smart Search for all assets from the admin job page afterwards; results are incomplete until it ends.
