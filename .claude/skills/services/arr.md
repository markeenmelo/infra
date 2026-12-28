# Arr apps

[arr.nix](../../../modules/services/arr.nix) runs Sonarr, Radarr, Aurral and slskd ([Music](#music)), Prowlarr and SABnzbd from
nixflix on bastion, on the media datasets shared with Jellyfin ([jellyfin](jellyfin.md)), the arr
databases in bastion's shared PostgreSQL ([identity](identity.md)). The file has two halves:
`namespaced`, the apps in the namespace, and `host`, which imports it and adds the secrets, Seerr, the
proxy entries and the firewall; the secrets the apps read are linked under
`/run/arr-secrets`.
nixflix wires Prowlarr to Sonarr and Radarr and both to SABnzbd from the declared
API keys; its setup units apply settings after every start, and delete any import list or release profile that
arr.nix does not declare, one added in the UI included. Their bind address also goes in as an
environment variable, which wins over `config.xml`: the setup units can only reach an app at the
namespace address, so an address carried in an old `config.xml` would keep it unreachable. SABnzbd's config is regenerated from
Nix at each start, so its categories unit reruns with it; its queue and logs live in the state
dataset.

All of them run in nixflix's WireGuard namespace on Private Internet Access, region `ca`
(Montreal), so indexer searches, metadata and downloads leave
only through the tunnel. PIA has no static WireGuard config: each start of the namespace signs in
with `pia/{username,password}`, registers a new key with one of the region's servers and writes the
config under `/run` ([vpn-watch.nix](../../../modules/services/vpn-watch.nix)), so a restart is a new
server and a new key. The account must not need a one-time code at that sign-in. Root on bastion
therefore holds the whole PIA account, not one tunnel key. nixflix confines them together: an app inside cannot reach one outside.
[vpn-watch.nix](../../../modules/services/vpn-watch.nix) restarts the tunnel when it fails or its handshake
goes stale, and starts the confined apps again each time it comes up. Their web UIs are
`sonarr.`, `radarr.`, `aurral.`, `slskd.`, `prowlarr.` and `sabnzbd.DOMAIN` through the LAN proxy, on
the LAN and the tailnet ([proxy skill](../proxy/SKILL.md)); Sonarr and Radarr sign in through
Authelia (OIDC, client secrets `arr/{sonarr,radarr}-oidc-client-secret`), letting in only the
account whose `sub` is `oidcSubject` in the module, since each takes a single user; they reach
`auth.DOMAIN` at Caddy on the bridge address, which their own `/etc/hosts` names, and trust
forwarded headers only from the bridge, where Caddy comes from. The public path would leave through
PIA and reach the edge from a hosting ASN it aborts and CrowdSec bans. Prowlarr,
SABnzbd and slskd have their own login off and sit behind Authelia (`forwardAuth`), which admits `marcos` alone, so whatever
opens a connection to one of them past Caddy controls it: Homepage's unit, for its widgets, and the other apps in the
namespace, except JobOps and `easynews-indexer`, whose `IPAddressDeny` refuses the namespace address the apps listen on.
SABnzbd pauses its queue once `tank` has less free space than `download_free` and `complete_free`,
since the downloads share the pool with Immich, OpenCloud and the repositories and have no quota.
The `arr` nftables table drops
anything forwarded through the namespace's bridge and lets only root and Caddy open new
connections into the namespace, besides each app's `localClients`: Seerr to Sonarr and Radarr, Homepage to the three behind `forwardAuth`. It also drops every new connection the namespace
opens towards bastion itself except to Caddy on the bridge address, where the LAN proxy aborts any
host but `auth.` from the namespace, so the apps reach no other listener on bastion; replies to bastion's
own connections pass. Each app's System page shows its failing health checks.

Seerr takes requests at `seerr.DOMAIN`, on the LAN and the tailnet, and runs outside the namespace because it
needs Jellyfin; its database stays in bastion's shared PostgreSQL ([identity](identity.md)); it signs in to Jellyfin as the declared native admin to set itself up, and its Sonarr and Radarr
setup units start from a timer a minute after boot or a deploy that changes them, outside the
switch, and retry until
the request profile exists, three minutes apart, giving up after fifteen tries (about 45 minutes), since no
unit ordering crosses into it. Its login
takes a Jellyfin password, since Seerr has no OIDC: people use their [lldap](lldap.md) one, which Jellyfin
checks ([Jellyfin](jellyfin.md#sign-in)). Seerr admits only who has an account there (`newPlexLogin`, which covers Jellyfin too), so a child who signs in to Jellyfin does not get in: an admin adds a person under Users > Import Jellyfin Users, after their first Jellyfin sign-in, and they may request. Requests go to Sonarr and Radarr on
`1080p Storage Efficient`, the profile Recyclarr syncs daily next to the TRaSH ones it already
manages. Its size caps are Sonarr's and Radarr's quality definitions, which
every profile shares, so they cap 1080p in all of them. Recyclarr talks only to the
apps, so it runs in the namespace. Sonarr and Radarr download from usenet only ([Aurral](#music) also uses Soulseek and yt-dlp): there is no torrent client and no
torrent indexer.

The usenet indexers take their keys from `arr/INDEXER-api-key` and rank at priority 10; DrunkenSlug
sits at 50, Prowlarr's lowest, so it answers only what the others miss, and Prowlarr stops
querying it at the free tier's 25 queries and 5 grabs a day. Easynews has no Newznab API, so `easynews-indexer` serves one on the namespace's loopback
for Prowlarr, signing in with the Newshosting username and `arr/easynews-password`; Prowlarr
reaches it with `arr/easynews-api-key`. SABnzbd downloads from Newshosting, then Tweaknews, both
on the Newshosting password and with strict certificate checks. Prowlarr's indexer and
application setup units print no response bodies, which can echo the keys they sent. An indexer
that fails to apply (its site down, a key rejected) is logged and the rest still apply; the unit
succeeds, so one unreachable site never fails a deploy.

## Music

Aurral finds, downloads and plays music at `aurral.DOMAIN`, and serves Subsonic apps at `/rest`. It downloads
from Soulseek first, then from Prowlarr's indexers through SABnzbd, then with its built-in yt-dlp, which stays on
until turned off in its settings. SABnzbd's free-space pause holds back neither Soulseek nor yt-dlp. It owns `/srv/media/media/music`, renaming and deleting files there, so
nothing else may write to it. Its state is in `/srv/nixflix-state/aurral`. Lidarr is left out because Aurral
does not need it and its metadata server is unreliable; Navidrome because Aurral and Jellyfin already play the folder.

It accepts only the MP3 and AAC tiers in `musicTiers`, the music counterpart of
`1080p Storage Efficient`, and never upgrades a file. The `aurral-slskd` unit saves them at every start, over
any change made under Settings > Downloads > Quality. FLAC is refused even when nothing else exists, and so
is most of what yt-dlp fetches, YouTube's AAC at about 128 kbps; adding `m4a-128` would let it through.

The same unit limits the default monitoring rules to albums, no EPs or singles, and leaves the other default rules
as set in Aurral. An artist with custom rules, a non-zero **Top tracks** and songs added by hand still bypass it.
Aurral has no setting that hides singles and EPs from its pages.

slskd is the Soulseek client. It shares the whole music folder, read-only, with anyone on the network, since
many users ban accounts that share nothing; peers see PIA's address. Aurral drives it
through its API; its own page shows uploads, queues and the connection. `slskd-port` reads the PIA server's name from its certificate, since a deploy only reloads the tunnel
and would not rerun a script that saved it, then asks PIA for a forwarded port, opens it in the namespace's firewall and gives
it to slskd, all again every five minutes, because PIA drops a port that is not renewed, a new tunnel means
a new port, and slskd forgets it on restart. Until it has one, slskd still works but cannot reach peers who
accept no connections either. That API call needs `remote_configuration`, which nixpkgs forces off, hence the
`mkOverride`. slskd's own state in `/var/lib/slskd` is lost on reboot, and it scans the folder again.

Aurral's sandbox replaces nixpkgs' read-only mounts (`mkForce` on `BindReadOnlyPaths`), since upstream's
`/etc/resolv.conf` and the namespace's land on the same path and systemd keeps only one. The `mkForce` on
the `aurral` and `slskd` users adds the uids nixflix means to pin but drops.

Everyone Authelia lets into the OIDC clients can sign in, and `marcos` is the admin. `OIDC_ONLY` turns passwords off, except the
one a Subsonic app uses. nixflix still needs a local admin, `marcos` with `arr/aurral-password`, to set Aurral up, and Aurral never joins it to
the Authelia one by name. On an empty state, deploy without `OIDC_ONLY`, sign in with that password and add single sign-on under Settings > Profile >
Sign-in methods; signing in through Authelia first makes a second account, `marcos-2`.

Aurral Pocket on Android supports only the Aurral version each release names in its `.aurral-version`, so
hold its updates in Obtainium until the server's version matches.

The secrets, once, before the first deploy:

```sh
f=secrets/hosts/bastion.yaml
for key in aurral-api-key aurral-password; do
  openssl rand -hex 32 | jaq -R . | sops set --value-stdin $f "[\"arr\"][\"$key\"]"
done
for key in slskd-api-key soulseek-username soulseek-password; do
  openssl rand -hex 12 | jaq -R . | sops set --value-stdin $f "[\"arr\"][\"$key\"]"
done
secret=$(openssl rand -hex 32)
printf %s "$secret" | jaq -R . | sops set --value-stdin $f '["arr"]["aurral-oidc-client-secret"]'
nix run nixpkgs#authelia -- crypto hash generate pbkdf2 --password "$secret" | awk '/Digest:/{print $2}' |
  jaq -R . | sops set --value-stdin $f '["authelia"]["aurral-client-secret-hash"]'
unset secret
```

Soulseek creates the account at the first sign-in with a name nobody has taken, so a random one needs no
registration. Read the local password with `sops -d --extract '["arr"]["aurral-password"]' $f`.
