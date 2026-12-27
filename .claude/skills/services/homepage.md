# Homepage

[homepage.nix](../../../modules/services/homepage.nix) runs Homepage on bastion at `start.DOMAIN`, the one page to look at daily; history and alert
rules stay in Grafana ([monitoring.md](monitoring.md)). The page is all Nix, so nothing is persisted and the unit's
state and cache are lost on reboot on purpose.

It has no login of its own: `forwardAuth` puts Authelia in front ([proxy skill](../proxy/SKILL.md)), and an `access_control` rule
lets the `fleet.operators` hosts through without one, by the tailnet address Caddy reports. That covers whoever is at those machines, and only
while they reach bastion over the tailnet: with Tailscale off the request comes from a LAN address and gets the sign-in. Everyone else
needs `marcos` and two factors.

**Problems** joins every `fleet.alerts` query on Prometheus, so a new alert appears by itself and "No items found" means none is above its
threshold; beside each stand the labels its summary names. It ignores an alert's `for`, so it shows a problem before the notification does, and leaves out the Loki alerts, since Homepage's
user may connect to Prometheus alone.

**Apps** come from `fleet.web.apps`: one missing from `groups` in the module lands under Other with a generic icon, so give a new app its name and icon there.
A dot is green when the hostname answers bastion through the LAN proxy with anything up to 403, a sign-in page included, so it proves the app
is up, not that it works. An app with `forwardAuth` gets no dot, since Authelia would answer for it. Bastion itself serves the page: when it is down there is no page, and healthchecks.io is what tells.

The widgets hold no API key; an app's own widget would need one, readable by this unit. The browser loads the icons from jsDelivr, since shipping them means
rebuilding the package at every update.

Zen opens the page as its home on the `fleet.operators` hosts. The policy sets the address and leaves "Open previous windows and tabs" to the user, since forcing the home
page would drop the open tabs at each start; with that setting on, the page shows only on Alt+Home.
