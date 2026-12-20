# Home Assistant

[home-assistant.nix](../../../modules/home-assistant.nix) runs nixpkgs' Home Assistant at
`home.DOMAIN` through the LAN proxy, on the LAN and the tailnet only
([proxy skill](../proxy/SKILL.md)), with no integration declared in Nix yet. The module lists
`default_config`'s parts instead of loading it, leaving out `cloud` and `homeassistant_alerts`,
which polls alerts.home-assistant.io; a release that adds a part to `default_config` needs it added here.

## Sign-in

Home Assistant has no OpenID Connect, so it keeps its own login, like Frigate. The first person
to open it after the first deploy runs its onboarding and becomes the owner, so the operator
onboards it right after that deploy. Users live in its `.storage`, not in Nix. Five failed logins
ban the client address for good; the ban is a line in `/var/lib/hass/ip_bans.yaml`, removed by
hand followed by a restart. It trusts
`X-Forwarded-For` from loopback, so a loopback guard lets only Caddy connect to it: any other
local process could otherwise claim any client address.

## Data

Its configuration entries, users, history (SQLite) and dashboards sit in `/var/lib/hass`, kept
under `/persist` and so in the backups.
