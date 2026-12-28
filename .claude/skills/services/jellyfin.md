# Jellyfin

[jellyfin.nix](../../../modules/services/jellyfin.nix) runs Jellyfin from the nixflix module
([nixflix.nix](../../../modules/services/nixflix.nix)), which every media app imports once: it sets nixflix's
state on `apps/nixflix` at `/srv/nixflix-state` and its media and downloads on `tank/media`, and
holds its directory setup until both are mounted. nixflix pins the users and groups the datasets
already belong to, so a reinstall keeps them.
Settings, libraries, plugins and users are applied by nixflix's oneshot units through Jellyfin's
API after every start; configuration lives in Nix, not in the dashboard.

It is served at `jellyfin.` by the LAN proxy and is not `public` ([proxy skill](../proxy/SKILL.md));
its `denied` list keeps the admin API off the public listener should it be published. Jellyfin
trusts `X-Forwarded-For` only from loopback, where both proxies run.

## Sign-in

People sign in through Authelia with the K0lin SSO plugin, the `jellyfin-sso` tack pin (a release
file, following its `v{version}` tags) because nixflix's plugin manifest
has no Jellyfin 12 build of it. The client is confidential (`client_secret_post`); its secret
reaches the plugin from sops and Authelia holds the digest ([identity](identity.md)).
Membership of `jellyfin` lets a person in and `jellyfin-admins` makes them an admin; the plugin
rewrites admin status from those groups at every login. The login page's button starts the flow at
`/sso/OID/start/authelia`. Pushed authorization is off as a `shortcut:` in the module.

nixflix needs one admin it can manage: the native `nixflix`, with `jellyfin/password`, which signs Seerr in once at its setup. The
setup units use the API key. Published, the public listener would deny password
sign-in, leaving Authelia and Quick Connect from the internet, and log each refused attempt as
`edge_denied`, so repeated password sign-ins from outside would earn a CrowdSec ban on every
hostname. TV and mobile apps cannot run the browser flow: they sign in with Quick Connect,
approved from a signed-in session.

Jellyfin also takes an [lldap](lldap.md) password from members of the same two groups there, through the LDAP plugin, which
is how people sign in to Seerr; it asks for no second factor. A first sign-in creates the account, and a later one
through Authelia adopts it, leaving its lldap password working. An account made by Authelia first belongs to the SSO plugin and refuses every password until an
admin sets its authentication provider to `LDAP-Authentication` once, under Dashboard → Users.

A child account is declared in `nixflix.jellyfin.users` with `mutable = false`, the LDAP plugin as its provider (`ldapProvider`) and
parental limits (`maxParentalRating`, `blockUnratedItems`, `accessSchedules`), signed in on the TV
by Quick Connect approved from a session signed in as the child. Libraries are not split by
rating: limits come from TMDb's ratings, so a library's `metadataCountryCode` decides which rating
system applies. nixflix wants a `password` too and sets it only when it creates the account; the LDAP plugin never asks for it, so it reuses `jellyfin/password`. The child is a user of the same name in [lldap](lldap.md), in the group `jellyfin` alone, so its password opens Jellyfin and
no other app. An SSO login adopts a native account of the same name, so nobody in lldap may be
named `nixflix`; neither plugin touches anyone's parental limits.

## Media and transcoding

Libraries are Movies and Shows under `/srv/media/media/{movies,tv}`, and Music, which nixflix adds
over Aurral's folder ([arr](arr.md#music)) and no parental limit covers; the cache sits on
`tank/media` so transcodes survive the root rollback, and trickplay is saved beside the media.
Jellyfin watches all three folders itself (`enableRealtimeMonitor`, which nixflix sets for Music), so what
Sonarr, Radarr and Aurral import or delete shows up without a scan. They have no Jellyfin connection ([arr.nix](../../../modules/services/arr.nix)):
from their VPN namespace they reach only Caddy for `auth.`, and nixflix would otherwise
turn the watcher off in favour of that unreachable connection.
