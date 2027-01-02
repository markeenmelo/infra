# Homepage

[homepage.nix](../../../modules/services/homepage.nix) runs Homepage on bastion at `start.DOMAIN`, the one page to look at daily; history and alert
rules stay in Grafana ([monitoring.md](monitoring.md)). The page is all Nix, so nothing is persisted and the unit's
state and cache are lost on reboot on purpose.

It has no login of its own: `forwardAuth` puts Authelia in front ([proxy skill](../proxy/SKILL.md)), and an `access_control` rule
lets the `fleet.operators` hosts and the operator's phone (`fleet.phoneAddresses`, which `tofu tailscale plan` checks against the device) through without one, by the tailnet address Caddy reports. That covers whoever holds those devices unlocked, and only
while they reach bastion over the tailnet: with Tailscale off the request comes from a LAN address and gets the sign-in. Everyone else
needs `marcos` and two factors.

**Problems** joins every `fleet.alerts` query on Prometheus, so a new alert appears by itself and "No items found" means none is above its
threshold; beside each stand the labels its summary names. It ignores an alert's `for`, so it shows a problem before the notification does, and leaves out the Loki alerts, since Homepage's
user may connect to Prometheus alone.

**Apps** come from `fleet.web.apps`: one missing from `groups` in the module lands under Other, on every tab, with a generic icon, so give a new app its name and icon there.
A dot is green when the hostname answers bastion through the LAN proxy with anything up to 403, a sign-in page included, so it proves the app
is up, not that it works. An app with `forwardAuth` gets no dot, since Authelia would answer for it. Bastion itself serves the page: when it is down there is no page, and healthchecks.io is what tells.

**Now**, **Downloads** on the Media tab, and Prowlarr, slskd and ntfy (its latest alert, which needs no key) on the Manage tab show live data through each app's API, over the LAN proxy like any client, or straight from the app when it is behind `forwardAuth`, as one of its `localClients`. The keys are the ones the apps
already use ([arr.md](arr.md), [jellyfin.md](jellyfin.md)), in a sops template the unit reads as its environment; Homepage calls the apps from bastion, so a key never
reaches the browser. They are full keys, since these apps have no read-only one here: whoever takes over Homepage's unit holds the media apps. That is why the
photos, home, budget and forge accounts are links alone, and why a widget for one of them needs a key limited to reading first.

**Agenda** reads the Blackboard feed the `College` calendar copies ([guests: hermes](../guests/hermes.md)) and the family's and the operator's Google calendars, each by its private
link (`homepage/family-ical-url`, `homepage/personal-ical-url`; Google's "Secret address in iCal format"). Homepage fetches them on bastion and
sends the browser the events, never a link, but it logs the whole address of a call that fails, so the unit's `LogFilterPatterns` drops that line for every
host outside the fleet; the line after it still says what went wrong.

**Frigate** shows the last detections, with their pictures in the response, to whoever the page admits. Frigate takes a request without
Authelia's headers for a viewer's, so the unit holds no password; one that forged them would be Frigate's admin ([frigate.md](frigate.md)).

The weather is for Toronto's centre, from Open-Meteo without a key; a closer place would publish where the house is, and the proxy denies pages the browser's location.

**Aurral** has no widget of its own: its card lists the download queue from Aurral's API with the admin key, which has no read-only form.

The page changes one thing: the button on Jellyfin's card pauses and resumes a stream, for anyone the page admits. Everything else is managed in the app
itself, which the Manage tab links to, with the app's own sign-in or Authelia's: a machine that skips the sign-in must not restart services.

The look is [homepage.css](../../../assets/homepage.css) over the desktop's default wallpaper, bound over the package's own `images` folder, since Homepage serves local images from
there alone. The colours on the health numbers are thresholds in the module, for the eye only; the alerts keep their own. The browser loads the icons from jsDelivr, since shipping them means
rebuilding the package at every update; an app missing there has its logo copied from its pin into that same folder.

Zen opens the page at every start on the `fleet.operators` hosts: the policy locks it, so "Open previous windows and tabs" cannot win over it, and the last session comes
back from the history menu. The same policy puts the home button on the toolbar, and `Alt + Home` opens the page too. A new tab stays Zen's own.
