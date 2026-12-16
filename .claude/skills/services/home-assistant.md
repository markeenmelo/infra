# Home Assistant

[home-assistant.nix](../../../modules/home-assistant.nix) runs nixpkgs' Home Assistant at
`home.DOMAIN` through the LAN proxy, on the LAN and the tailnet only
([proxy skill](../proxy/SKILL.md)). It is the base for the kitchen display and, later, the voice
assistant.

## Sign-in

Home Assistant has no OpenID Connect, so it keeps its own login, like Frigate. The first person
to open it after the first deploy runs its onboarding and becomes the owner, so the operator
onboards it right after that deploy. Users live in its `.storage`, not in Nix. Five failed logins
ban the client address for good; the ban is a line in `/var/lib/hass/ip_bans.yaml`, removed by
hand followed by a restart. It trusts
`X-Forwarded-For` from loopback, so a loopback guard lets only Caddy connect to it: any other
local process could otherwise claim any client address.

## Calendar

The CalDAV integration reads the `Family` collection from Radicale through OpenCloud's proxy as
`kitchen` ([calendar](calendar.md)). OpenCloud makes accounts only at a first Authelia sign-in, so
`kitchen` is a person the module adds to Authelia (`opencloudUser`), with its email and password
hash under `authelia/kitchen-*` ([identity](identity.md)). Like any person with `oidc`, it can sign
in to every OpenID Connect app. Its OpenCloud app token is
`home-assistant/caldav-token`, rendered into a root-owned `secrets.yaml` that the unit takes as a
credential and links into `/var/lib/hass` before each start. Every account reads, writes and
deletes events in `family`, so the token, and every Home Assistant user through its calendar
entity, can edit and delete family events; beyond them it reaches only what `kitchen` owns in
OpenCloud (its empty files, calendar and contacts). To create or replace it:
sign in to OpenCloud as `kitchen`, create an app token in its settings, and store it:

```sh
read -rs t && printf %s "$t" | jaq -R . |
  sops set --value-stdin secrets/hosts/bastion.yaml '["home-assistant"]["caldav-token"]'; unset t
```

Home Assistant lists calendars only when it starts, so on the first start, before Radicale has
linked `family` into the new home, `calendar.family` is missing until the next restart.

## Data

Its configuration entries, users, history (SQLite) and dashboards sit in `/var/lib/hass`, kept
under `/persist` and so in the backups.
