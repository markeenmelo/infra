# Home Assistant

[home-assistant.nix](../../../modules/services/home-assistant.nix) runs nixpkgs' Home Assistant at
`home.DOMAIN` through the LAN proxy, on the LAN and the tailnet only
([proxy skill](../proxy/SKILL.md)), and `extraComponents` carries the
packages of the integrations set up in its UI: Ecovacs for the vacuum, by the Ecovacs account, and Remote Calendar for the family's
Google calendar, by its secret iCal address, which reads events and adds none. Setting it drops the option's
default, so `default_config`, `met` and `esphome`, whose packages the onboarding needs, are listed too. Both credentials sit in its `.storage`. Frigate's integration is a
custom component, set up in the UI after MQTT: broker `127.0.0.1:1883` without a login, then Frigate at `http://127.0.0.1:5000` ([frigate.md](frigate.md)). Its option "Enable the
unauthenticated notification event proxy" is on by default and serves an event's snapshots and clips
without a login to anyone who has its id, so turn it off. The module lists
`default_config`'s parts instead of loading it, leaving out `cloud`, `homeassistant_alerts`,
which polls alerts.home-assistant.io, and `go2rtc`, which needs a server of its own: the camera plays over HLS. A release that adds a part to `default_config` needs it added here.
nixpkgs would also grant the unit network administration and start BlueZ, for Bluetooth, whose driver [server.nix](../../../modules/operating/server.nix) blocks; the module takes both back and keeps only the raw sockets that DHCP discovery reads.

Garbage pickups come from the City of Toronto through nixpkgs' `waste_collection_schedule`, set up in the UI because the repository is
public and it asks for the street address: add Waste Collection Schedule, pick Canada, then Toronto (ON) with the `toronto_ca` source, not the
Circular Materials one, and title the calendar `Garbage`, since the dashboard reads `calendar.garbage`. It sends the address to the City's geocoder at each fetch.

The Blink doorbell comes through [blink-instant-events.nix](../../../pkgs/blink-instant-events.nix), upstream's Local Camera Vision, since Home
Assistant's own Blink integration has neither the button press nor live view. In the UI, add Local Camera Vision, pick Blink account and sign in, then
its Configure, Sign in for instant events: that second sign-in is what makes Blink push. A press is the event `doorbell_press` on the doorbell's
`blink_event` entity, and clips play from Media, Blink clips. Blink records clips only with a subscription or a Sync Module holding a USB
drive, and everything passes through its cloud. Its password is not kept, but the tokens in `.storage` open the account. It is unofficial, so Blink can break it. Its face and package
detection needs a separate server that is not run here.

Deliveries come through [parcels.nix](../../../pkgs/parcels.nix), which reads shipping emails and shows them as `todo.parcels`. In the UI, add IMAP
for a mailbox that receives only delivery mail, since its password opens the whole mailbox and Parcels marks what it reads as read, then add Parcels
on top of it, with a 17TRACK account for live status and AI left at none. A parcel with no email is added by hand: add an item to the list, then
put `tracking: NUMBER` in its description. Upstream's rules are British, so the module writes the Canadian ones to `parcels_rules.yaml` before every
start; the carriers' sender domains there are their website domains, so check them against a real email with the action `parcels.test_email`.
17TRACK sees the tracking numbers, and returns are read only from Amazon UK.

Popups on the TVs come through [pipup.nix](../../../pkgs/pipup.nix). Each TV needs the PiPup app of that fork (not the Play Store's), installed
over ADB, which also grants it the right to draw over other apps; then add PiPup in the UI once per TV, by its address and port 7979, since
discovery does not cross the VLANs. A doorbell press or a Frigate alert shows the front yard camera for 30 seconds on every TV added; one that is asleep stays asleep. The TV
must hold the `shared` and `player` roles in [main.tf](../../../opentofu/unifi/main.tf) to be reached and to fetch the picture from bastion. The app takes
popups from any device that reaches the TV, without a login. Automations are `config.automation`: the UI's editor saves to a file that is not loaded.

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
ignored: `atomic-calendar-revive` shows today and tomorrow, which the built-in calendar card cannot. A second one shows two weeks of garbage pickups. The deliveries card is the built-in to-do list. Above the camera, a Markdown card
shows what needs attention and hides when nothing does: a ring of the doorbell, a Frigate alert, and `sensor.family_reminders`, which
names the bins to put out from the evening before and the family's events an hour ahead. `advanced-camera-card` goes to live on a Frigate alert and
plays the camera live and opens what Frigate recorded, from its gallery and timeline buttons, through the Frigate integration. The timers set by voice on the tablet show under the clock. The volume slider and the restart button act on the [tablet](../hosts/surface.md#dashboard). `kiosk-mode` hides the
sidebar and header where the address ends in `?kiosk`, as on [surface](../hosts/surface.md#dashboard), which `web.clients` keeps to this app.

## Voice

Speech is handled on bastion, in English, and no audio leaves it: Parakeet turns it into text and Piper answers
aloud, both behind Wyoming servers, their model and voice pinned in tack's `voice` group ([Pins](../nix/SKILL.md#pins)). Parakeet's server downloads nothing; Piper offers its whole catalogue in the UI: a voice other
than the pinned one is downloaded when picked and lost at the next reboot, so change both `piper-voice` pins too.
Voice reaches only what is ticked under Settings > Voice assistants > Expose.
In the UI, add the Wyoming Protocol integration twice, at `127.0.0.1` ports 10300 (speech to text) and 10200
(text to speech), then pick both in the assistant under Settings > Voice assistants. `internal_url` is the public name too: a speaker is told to
fetch the spoken answer from it, and without it Home Assistant names port 8123 on the LAN, which is closed. The tablet that listens is [surface](../hosts/surface.md#voice).

What Home Assistant's own commands do not match can go to Claude, through the `anthropic` integration. It is added in the UI with
an API key of its own from the Console organization that receives the Max plan's monthly API credits, never the
`agents/claude-token` subscription token. Then pick Claude as the assistant's conversation agent and leave "Prefer handling commands locally" on:
only the rest is sent to Anthropic, as text, with the names and states of the exposed entities. Claude can control those
entities and no others. The key is kept in plain text in Home Assistant's `.storage`, so it is in the backups too: its workspace's spend limit bounds what a leaked one costs.
With the credits spent and none bought, Claude stops answering until the next cycle and the local commands go on working.

## Sign-in

People sign in through Authelia only, with nixpkgs' `auth_oidc` component, a public client with PKCE. Home Assistant's own login is off. The [tablet](../hosts/surface.md#dashboard),
which reaches no other app, gets in by its tailnet address (`trusted_networks`) as `tabletUser` alone, without a password. That provider stays
first in `auth_providers`, or `auth_oidc` sends the tablet to Authelia too. The first Authelia sign-in links to the Home Assistant user whose username is
the same, and nobody without one gets in: make that user first. The link stays on because only
the operator makes names on either side. The phone app shows a code to enter in a browser. Someone removed from Authelia keeps the
sessions they have until they are removed in Home Assistant too.

Making a user with a username, or onboarding an empty state, needs Home Assistant's own login: deploy with
`{ type = "homeassistant"; }` after `trusted_networks` in `auth_providers`, make the user, then deploy without it. If it was
the tablet's, set `tabletUser` to the new id. Whoever opens an empty state first becomes the owner, so the operator onboards it right after that deploy.

Users live in its `.storage`, not in Nix. Five failed logins
ban the client address for good; the ban is a line in `/var/lib/hass/ip_bans.yaml`, removed by
hand followed by a restart. It trusts
`X-Forwarded-For` from loopback, so a loopback guard lets only Caddy connect to it: any other
local process could otherwise claim any client address.

## Data

Its configuration entries, users, history (SQLite) and the dashboards made in the UI sit in `/var/lib/hass`, kept
under `/persist` and so in the backups.
