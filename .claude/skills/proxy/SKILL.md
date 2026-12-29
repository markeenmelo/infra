---
name: proxy
description: "The public edge: the passthrough on the edge host that forwards TLS unread to bastion's public listener, with its PROXY protocol trust; that listener on bastion, Caddy with a wildcard certificate by Porkbun DNS-01, the hostnames it serves, the headers it strips and the admin paths it denies; CrowdSec bans decided on bastion and enforced at the edge's firewall; where certificates, logs and ban state live; bastion's LAN proxy and the tailnet split DNS that keep home traffic off the WAN. Use before touching modules/proxy/ or pkgs/caddy.nix, publishing or removing a hostname, or debugging HTTPS, name resolution of the domain, or bans."
---

# Edge proxy

[edge.nix](../../../modules/proxy/edge.nix) is the whole public surface, in two halves, so that the
cloud host never reads what it carries ([hosts: edge](../hosts/edge.md)).

The `passthrough` role on the edge host is nginx: the stream module forwards TCP 443 to bastion
over the tailnet with PROXY protocol. Port 80 is closed, at the border too, so the host parses no cleartext request: browsers try https first and
every response sets HSTS, and a client that insists on `http://` gets no answer; `virtualHosts` is forced empty, since nixpkgs' default `localhost` host would otherwise listen there. There is no HTTP/3, so
nginx needs no UDP; the edge's only other open ports are LiveKit's for Xuxulo (TCP 7881 and UDP
50000-50099, [xuxulo.nix](../../../modules/services/xuxulo.nix)), which skip `countries` and the hosting
networks and meet only the bouncer, and Tailscale's. TLS ends on bastion, so the host holds no certificate and no
Porkbun key and keeps no access log; nginx comes from the binary cache, so the one-core host
compiles nothing. Since bastion sheds an abusive client only after the edge already holds its
connection open, the edge caps the connections one address may hold, and its connection ceiling
is raised well above nginx's default so a few dozen sources cannot exhaust it with connections
that never send a request, which bastion neither logs nor bans.

The `night` role ([night.nix](../../../modules/proxy/night.nix)) stops nginx and LiveKit on the edge while the
operator sleeps, so no published app is reachable from outside (`fleet.night`): timers stop and start them,
cutting open connections, and an `ExecCondition` skips any start in between, a boot's or a deploy's included. The
LAN and the tailnet keep every app but `video.`, which runs on the edge. Tailscale stays up, and with it SSH and
deploys. The firewall's ports stay open with nothing behind them. LiveKit waits on its
first stop signal for every participant to leave, so its `ExecStop` sends one and systemd's own is the second, which forces it; otherwise a call
still running would end in a kill and a failed unit.

The `public-proxy` role on bastion is a second Caddy listener on `fleet.publicPort`, in the LAN
proxy's process and holding its wildcard certificate, obtained from Let's Encrypt alone through
Porkbun DNS-01. It takes the client's address from the PROXY header of the edge host alone and
refuses a header from any other source; the firewall admits the port from that host on the
tailnet interface only, and the tailnet policy's test keeps the edge off the LAN proxy, the
cache, the state database, the game cache and the routed LAN subnets ([opentofu skill](../opentofu/SKILL.md)); bastion's
`lan-proxy-edge` table also drops whatever the edge's IPv4 and IPv6 tailnet addresses open on bastion but this listener, the ban API and
the edge's telemetry ports, and whatever they send for bastion to forward (`tofu tailscale plan` fails
when the edge's real addresses drift from them), so a
policy mistake still leaves the LAN proxy, which has no geofence or bans, and the LAN behind bastion out of its reach. A connection that reaches
the listener with no header counts as its sender: the edge's own address is outside `countries`
and is aborted, so a passthrough that stops sending the header fails closed. The loopback
exemption in `policy` is for the edge's probes of its own port, run while an app is published, which arrive with a loopback
client address; it covers every process on the edge (the edge resolves the published names to
127.0.0.1, so any of them, LiveKit included, skips `countries` and the hosting networks and is
never banned), and a local process on bastion, which reaches the apps on loopback anyway.

Everything decided per request lives in `policy` in edge.nix: one `handle` per published
hostname, forwarding to the app's address and port. Anything else on the wildcard is aborted
without a response, so scanners learn nothing, and with no app `public` the listener aborts every
request. An app that speaks OIDC signs in through Authelia itself, since mobile clients cannot pass a forward-auth portal.
The ones that cannot, Xuxulo, [Homepage](../services/homepage.md), Frigate, Prowlarr, SABnzbd, slskd and MinusPod, have no login or have
it turned off, and [lldap](../services/lldap.md)'s has no second factor; all need a browser, but for the [phone's Frigate app](../services/frigate.md): `forwardAuth` makes both proxies ask Authelia first (the `authelia` snippet in
[caddy.nix](../../../modules/proxy/caddy.nix)) and hand the app only the `Remote-*` headers Authelia
returns, after the `identity` snippet has stripped the client's. Authelia's session cookie is set on
the whole domain for that, so the `session` snippet removes it from every request but `auth.`'s
before the app sees it; Caddy runs `forward_auth` first, which still reads it. Publishing an app
that signs in through Authelia means publishing `auth.` with it, because the single sign-on
redirects there from wherever the user is.
An app whose pages use the camera and microphone sets `media`, which replaces the default
`Permissions-Policy` (camera and microphone denied) with one allowing them for the app's own origin.
`video.` is the one app served from another host: LiveKit on the edge, reached over the tailnet. Both proxies import
`remote` for an app at the edge's address: its responses lose `Set-Cookie` and `Clear-Site-Data` and carry a Content-Security-Policy that loads and runs
nothing, so the edge can neither set a cookie on the domain nor run a page under it.

Every app is reachable on the LAN and the tailnet, and a `public` one on the WAN as well; there
is no third tier. That includes ntfy, whose `alerts` topic describes the fleet and is readable
without a login.

Every forwarded request loses the `Remote-*` and `X-Forwarded-*` identity headers in every spelling with `_` for any `-`, which WSGI and CGI apps
read as the same variable, so only
Authelia on bastion can set them, and every response, from both listeners, gets the security headers in the `headers` snippet of [caddy.nix](../../../modules/proxy/caddy.nix): the ones marked `?` are defaults an app's own value replaces, and there is no Content-Security-Policy, since one policy cannot fit every app. Each app's
admin paths (Jellyfin's, including password changes, Immich's admin areas, and OpenCloud's user,
group and role management) are
answered 404 by the public listener as defence in depth, each app's own authorization being the primary control:
administering those apps happens over the LAN or the tailnet, never through the public hostname. Each app's `denied` list says which logins the public hostname still takes, and its `blocked`
list names routes both proxies answer 404, closed on the LAN and the tailnet too (an app's
unauthenticated setup route, or a password login); the public listener logs both lists as denials; bans there come from CrowdSec, and a per-address `rate_limit` zone answers 429 past a ceiling set above an Immich thumbnail burst.

Requests from outside the app's `countries` (Canada unless the app names others), from the `hosting` networks (clouds and server hosts, where scanners run, Canadian addresses included) and from the `crawlers` user agents are aborted without a response before any app sees them, the answer an unpublished name gets, so a refusal reveals nothing; `/robots.txt` on a published name disallows everything. A household member abroad, or on a VPN that exits through a hosting network, uses the tailnet. The lookups use the DB-IP
country and ASN databases packaged in nixpkgs, so they update with the nixpkgs pin and need no account.
Tailnet clients never need the edge, even behind a foreign exit node: the split DNS sends the
domain to bastion directly.
An app module declares itself with `fleet.web.apps.SUBDOMAIN` (port, `public`, denied and blocked paths, `countries`, `forwardAuth`,
[caddy.nix](../../../modules/proxy/caddy.nix)): both proxies route an app to loopback, or to its
`address` when the app lives in another network namespace or in a guest, and only a `public` one is served by
the public listener. No app in `fleet.web.apps` has a port open on any interface, so nothing reaches
one past the denied and blocked paths and the country check. The wildcard record already
resolves it ([opentofu skill](../opentofu/SKILL.md#porkbun)), so publishing an app is a deploy of bastion. Certificates, the ACME account and the JSON access logs CrowdSec reads live
in Caddy's data and log directories under `/persist`; the log keeps no query strings, no
credential headers and no share tokens in paths, since the published apps carry credentials in
all three (the URI filters apply in sequence, so the query strip and every path redaction all
run), and Caddy rolls the file itself, keeping a week (`roll_keep_for`), which CrowdSec's minutes of tailing
and a week of debugging need. The `caddyfile-HOST` check validates the generated
Caddyfile, as configured and with every app forced `public` so the unpublished routes stay tested, with the pinned Caddy, which also compiles every regex, and asserts on the adapted
config that identity headers are stripped before any proxying route and that Authelia's session cookie
reaches no upstream but Authelia ([caddy-session.jq](../../../assets/caddy-session.jq)), that an app at the edge's address is proxied only after the `remote` headers ([caddy-remote.jq](../../../assets/caddy-remote.jq)), and that
each client's path limit aborts before its app's routes ([caddy-client-paths.jq](../../../assets/caddy-client-paths.jq)) and each client's
allow-list aborts before any route serving an app outside it ([caddy-client-apps.jq](../../../assets/caddy-client-apps.jq)), so a bad matcher, filter
or directive order fails CI instead of the edge. A config reload gives running requests a minute
(`grace_period`) and keeps a proxied websocket five minutes (`stream_close_delay`), so a deploy
does not drop every Xuxulo table and call at once. That holds for the `fleet.web.clients` guests
too: a deploy that narrows a client's apps cuts its open websockets only after those five minutes.

[crowdsec.nix](../../../modules/proxy/crowdsec.nix) bans at the edge's firewall, not in Caddy. The
`crowdsec-engine` role on bastion tails the public listener's access log as a member of the
`caddy` group, the hub `caddy` collection parses it and
supplies the generic HTTP scenarios, and one local scenario bans an address after repeated
denials by the listener itself, which marks them with an `edge_denied` field in the access log and nothing in the response, so backend errors never
count; the community blocklist comes from the central API the setup unit registers with
on first boot. The engine serves ban decisions on `fleet.bansPort` to the tailnet; its API listens on every
address, so bastion's firewall rule admitting only the edge over `tailscale0` is what keeps the rest
of that API (machine registration included) from anyone else;
`crowdsec-bouncer` on the edge pulls them and drops banned addresses in nftables, the firewall
backend of every host ([caddy.nix](../../../modules/proxy/caddy.nix)), before they cross the tailnet.
The bouncer's `systemd.tmpfiles.settings` entry is forced empty: nixpkgs' module makes a registration directory owned by the engine's user, which the edge does not have. A reload of nftables recreates the bouncer's tables empty, so it also restarts the bouncer, which
pulls every active decision again.
Bastion runs no bouncer of its own, since every public connection reaches it from the edge's
address. The hub's `whitelists` parser keeps loopback and private sources out of every scenario:
the edge's own probes, while an app is published, reach the listener as 127.0.0.1, and a ban on that address would cut the
edge off from itself. The bouncer's key is `edge-bouncer-key` in `secrets/shared/crowdsec.yaml`, which both hosts read
([operating: secrets](../operating/secrets.md)), and reads decisions only; bastion registers it whenever
the API does not accept it, so a rotated key needs no command and an unchanged one leaves no
moment in which the edge is refused. The edge's bouncer restarts on failure, so it comes back by
itself after bastion was away, and a deploy of the edge does not hinge on bastion answering.
Bastion is still deployed first, so the key is known when the bouncer first asks. Ban length grows
with each repeat. A home browser resolving over DNS-over-HTTPS reaches a published app through the edge
instead of the LAN proxy, and an unpublished one not at all, and a few admin pages there would ban the household's own address, so
Zen's enforced policies ([zen.nix](../../../modules/desktop/zen.nix)) turn DNS-over-HTTPS off. The hub is pinned to a commit so `cscli hub update` cannot change what the
engine runs: the `crowdsec-hub` tack pin holds it, `nix run .#update` moves it to the hub's head, and `nix run .#tack -- look -v crowdsec-hub` lists the commits a move brings ([nix: pins](../nix/SKILL.md#pins)). State under `/var/lib/crowdsec`
(database, hub, API credentials) persists, and the engine runs as a static user so the
persisted files keep their owner across reboots.

## LAN proxy

[lan-proxy.nix](../../../modules/proxy/lan-proxy.nix) is bastion's Caddy for the same wildcard name,
so LAN and tailnet clients reach the apps without crossing the WAN or the edge. Tailnet clients
get there through dnsmasq on bastion's tailnet interface, which the tailnet's split DNS queries
for the domain and which answers every name under it with bastion's tailnet address, the game cache's
download names with the cache address ([services: lancache.md](../services/lancache.md)), and refuses
everything else; another record type for those names gets an empty answer (`local`), since
dnsmasq would otherwise refuse it and a client would retry; LAN clients through the gateway's wildcard record to bastion's LAN address.
It serves 443 on the LAN and the tailnet, and the tailnet policy keeps the edge off it. It also
listens on the arr namespace's bridge. A client in `fleet.web.clients` ([caddy.nix](../../../modules/proxy/caddy.nix)), the arr
namespace, the two guests and [surface](../hosts/surface.md#dashboard), reaches only the apps its entry lists: the LAN proxy aborts every other
host from its addresses ([services: arr.md](../services/arr.md), [guests](../guests/SKILL.md)). This proxy and
bastion's public listener share [caddy.nix](../../../modules/proxy/caddy.nix): the package, the Porkbun keys, the
persisted certificates, and the DNS-01 snippet, whose checks ask public resolvers, since
the LAN's resolver may answer the domain locally. It keeps no access log: app URLs carry
credentials and nothing reads it.

The Caddy package ([pkgs/caddy.nix](../../../pkgs/caddy.nix)) pins each plugin's version (Porkbun DNS-01, MaxMind geolocation, rate limit) and a hash that covers the Go module tree of
Caddy and the plugins, so a nixpkgs bump that moves Caddy changes it as much as a plugin update.
