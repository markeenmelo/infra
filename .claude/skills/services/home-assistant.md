# Home Assistant

[home-assistant.nix](../../../modules/home-assistant.nix) runs nixpkgs' Home Assistant at
`home.DOMAIN` through the LAN proxy, on the LAN and the tailnet only
([proxy skill](../proxy/SKILL.md)), and `extraComponents` carries the
packages of the integrations set up in its UI: Ecovacs for the vacuum, by the Ecovacs account, Spotify ([Music](#music)), and Remote Calendar for the family's
Google calendar, by its secret iCal address, which reads events and adds none. Setting it drops the option's
default, so `default_config`, `met` and `esphome`, whose packages the onboarding needs, are listed too. Both credentials sit in its `.storage`. Frigate's integration is a
custom component, set up in the UI after MQTT: broker `127.0.0.1:1883` without a login, then Frigate at `http://127.0.0.1:5000` ([frigate.md](frigate.md)). Its option "Enable the
unauthenticated notification event proxy" is on by default and serves an event's snapshots and clips
without a login to anyone who has its id, so turn it off. The module lists
`default_config`'s parts instead of loading it, leaving out `cloud`, `homeassistant_alerts`,
which polls alerts.home-assistant.io, and `go2rtc`, which needs a server of its own: the camera plays over HLS. A release that adds a part to `default_config` needs it added here.

Ecovacs refuses the login Home Assistant ships, so [ecovacs-login.nix](../../../pkgs/ecovacs-login.nix) replaces
that integration with a copy of itself carrying an unmerged upstream fix, which signs in as the current app does.
An update that touches the patched files, or brings the fix, fails the build: drop the package if the release can
log in, else move the patch.

Home Assistant ignores an `http` block in `configuration.yaml` once it has imported it, and drops the
import unless someone confirms it in the UI within five minutes. So the unit writes the HTTP settings
to `.storage/http` before every start, in the store's version 1 format: Home Assistant upgrades that
as the confirmed settings, checks it and fills in the defaults. A change under Settings > System >
Network > HTTP server lasts until the next start.

The Family dashboard is `lovelaceConfig`, so the UI cannot edit it; others made there stay in `.storage`. It names
entities as the UI does, so renaming one there breaks its card here. Its room buttons name Home Assistant areas, which the
vacuum's rooms are matched to in its entity's settings, Map vacuum segments to areas; a room not matched there is not cleaned. A card Home Assistant lacks comes from
`customLovelaceModules`, which moves the card list into Nix, so one added under Settings > Dashboards > Resources is
ignored: `atomic-calendar-revive` shows today and tomorrow, which the built-in calendar card cannot. `advanced-camera-card`
plays the camera live and opens what Frigate recorded, from its gallery and timeline buttons, through the Frigate integration. The timers set by voice on the tablet show under the clock. The volume slider and the restart button act on the [tablet](../hosts/surface.md#dashboard). `kiosk-mode` hides the
sidebar and header where the address ends in `?kiosk`, as on [surface](../hosts/surface.md#dashboard), which `web.clients` keeps to this app.

## Voice

Speech is handled on bastion, in English, and nothing said leaves it: Parakeet turns it into text and Piper answers
aloud, both behind Wyoming servers, their model and voice pinned in tack's `voice` group ([Pins](../nix/SKILL.md#pins)). Parakeet's server downloads nothing; Piper offers its whole catalogue in the UI: a voice other
than the pinned one is downloaded when picked and lost at the next reboot, so change both `piper-voice` pins too.
Voice reaches only what is ticked under Settings > Voice assistants > Expose.
In the UI, add the Wyoming Protocol integration twice, at `127.0.0.1` ports 10300 (speech to text) and 10200
(text to speech), then pick both in the assistant under Settings > Voice assistants. `internal_url` is the public name too: a speaker is told to
fetch the spoken answer from it, and without it Home Assistant names port 8123 on the LAN, which is closed. The tablet that listens is [surface](../hosts/surface.md#voice).

## Music

"Play QUERY" searches Spotify and plays on [surface](../hosts/surface.md#music). Home Assistant's own Spotify integration cannot search, so
[spotify-search.nix](../../../pkgs/spotify-search.nix) replaces it with a copy that can and that starts everything on the
speaker named Surface, whatever else is playing, or fails when Spotify does not list it. Songs come first, but an artist or album of exactly
that name wins unless the top song has it too, so "play Queen" is the band and not a lesser song called Queen; "play the album QUERY", or artist, song or playlist, searches just that kind.

Add the Spotify integration in the UI with the client ID and secret of an app of your own from Spotify's developer dashboard, whose redirect
URI is `https://my.home-assistant.io/redirect/oauth`; both stay in `.storage`. Then expose its player to the assistant and put it in
the same area as the tablet's device: without an area on both, "play" finds no speaker.

## Sign-in

Home Assistant has no OpenID Connect, so it keeps its own login, like Frigate. The first person
to open it after the first deploy runs its onboarding and becomes the owner, so the operator
onboards it right after that deploy. Users live in its `.storage`, not in Nix. Five failed logins
ban the client address for good; the ban is a line in `/var/lib/hass/ip_bans.yaml`, removed by
hand followed by a restart. It trusts
`X-Forwarded-For` from loopback, so a loopback guard lets only Caddy connect to it: any other
local process could otherwise claim any client address.

## Data

Its configuration entries, users, history (SQLite) and the dashboards made in the UI sit in `/var/lib/hass`, kept
under `/persist` and so in the backups.
