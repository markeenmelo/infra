# Monitoring

[monitoring.nix](../../../modules/services/monitoring.nix) runs the stack on bastion, every port on loopback except the ones Alloy takes other hosts' telemetry and the gateway's syslog on.
Each exporter sits beside what it measures (SMART here, the UPS and ZFS in the bastion host's `ups.nix` and `data.nix`)
and adds its port to `fleet.scrapeTargets`, which becomes a Prometheus job. Prometheus, Loki and
every scrape target answer without authentication, so an nftables guard admits only root and the
stack's own users (pinned uids) to Loki's ports, every `fleet.scrapeTargets` port and the ports Alloy receives other hosts' telemetry
on, with [Homepage](homepage.md) admitted to Prometheus's port alone, and refuses the gateway's syslog port to every local sender; otherwise
any service on bastion could read the whole journal through Loki or push data under another host's name. Exporter ports
(`ports` in the module) stay clear of OpenCloud's internal block from 9100.
Alloy ships bastion's journal to Loki.
The node exporter cannot measure a mount inside a folder closed to it, such as Immich's private library, so the thumbnails
dataset has its own alert, `Immich thumbnails almost full`, on the ZFS exporter's figures, which also fires when they are missing. That exporter reads only
the thumbnails' pool, so it never wakes `tank`'s disks.
Prometheus's, Loki's and Alloy's data lives under `/persist` and stays out of the backups ([backups skill](../backups/SKILL.md)):
losing it costs history, nothing else. On a host with a `fleet.hosts.HOST.lan` fact, Alloy
also takes the UniFi gateway's syslog (firewall blocks, IPS detections, admin activity) over UDP
from the gateway alone and stores the lines unparsed under `host="gateway"`
([opentofu skill](../opentofu/SKILL.md)).

Grafana sits behind the LAN proxy at `grafana.`, on the LAN and the tailnet ([proxy skill](../proxy/SKILL.md)).
People sign in through Authelia; membership of `grafana-admins` makes them Grafana admins and
everyone else is refused ([identity](identity.md)). The local `admin` with
`grafana/admin-password` is the break-glass login. Grafana reads that secret only when it creates
its database, so rotating it also means setting the new value on the `admin` user under
Administration → Users while signed in through Authelia; changing the secret alone restarts
Grafana and changes nothing. Datasources (`prometheus`, `loki`) and
dashboards are provisioned read-only: change them in Nix, not in the UI. Dashboards are
community ones from grafana.com, each a `dashboard-NAME` pin of tack's frozen `grafana` group
([nix: pins](../nix/SKILL.md#pins)), with their datasource input replaced by the provisioned uid; a
new dashboard is an `[inputs.grafana.dashboard-NAME]` pin with `frozen = true` and a name in the list in monitoring.nix. The iGPU's is ours, [igpu-dashboard.json](../../../assets/igpu-dashboard.json),
over the metrics [igpu.nix](../../../modules/hosts/bastion/igpu.nix) samples from `intel_gpu_top` every minute. The UPS dashboard's wattage panel has its
query corrected on the way in; that figure is the draw of everything on the UPS, not of bastion
alone.

## Other hosts

A host that imports `telemetry` runs Alloy, which scrapes its node metrics and every
`fleet.scrapeTargets` endpoint, probes every `fleet.probes` URL (the
public hostnames but those behind `forwardAuth`, where Authelia answers a probe 401 before the app is reached, a path the `auth` probe already covers; none while no app is `public`, which the edge resolves to loopback so its own probes skip the country
rule and CrowdSec; they test the passthrough, the tunnel, bastion's public listener and the apps, not reachability from outside), and
ships the journal, with the value of any URL parameter whose name ends in a credential word, after
`?`, `&`, `#` or `;`, replaced by `<redacted>` (the Bitwarden desktop app logs its vault token in its
notification-hub URL); bastion's gateway syslog takes the same stage. The words and the cases they
must catch are `redact` and `checks.log-redaction` in [monitoring.nix](../../../modules/services/monitoring.nix). Caddy serves its metrics on a loopback port of their own; its admin API on 2019,
which can rewrite its config and expose the Porkbun keys it holds, admits only root and Caddy on
every host ([caddy.nix](../../../modules/proxy/caddy.nix)). It pushes to the port pair in its
`fleet.hosts.HOST.telemetry`; bastion's Alloy listens on that pair, stamps `host=HOST` and forwards
into the local Prometheus and Loki, and its firewall admits the pair only from that host's tailnet
address, with a tailnet grant for the same ports ([opentofu skill](../opentofu/SKILL.md)). Nothing
is authenticated, an accepted risk: a compromised host can push false data under its own name but
read nothing; bastion stamps both `host` and `instance` with the sender, so it cannot pose as another
host. Each `fleet.hosts.HOST.alwaysOn` sender gets `Host silent HOST`, since its own alerts, the
edge's probes among them, stop with it and no data counts as fine. The other senders get none of
the per-host alerts (the `asleep` set in the module), since a machine that is shut, asleep or off
the tailnet is normal and a games drive runs full. Every sender retries its log pushes forever, so while bastion is out
of reach Alloy's queue fills and then stops reading the journal, which holds the backlog until the
tailnet returns; Loki refuses pushed lines over a week old (its default ingestion window, apart
from how long it keeps what it stored). Every Alloy, bastion's included, keeps its state under `/persist`, except on a host whose journal is volatile (edge), which has no earlier boot's journal to resume in and loses with a reboot the metrics it had not yet pushed; so the others resume
from their journal position after a reboot instead of shipping the last 12 h again, but still skips
lines older than 12 h, so a laptop rebooted after more than 12 h away loses the lines it never
sent. `Logs silent HOST` catches a push that retries forever on a batch Loki keeps refusing, and
on bastion a journal reader that stalled while the other hosts' lines still arrive: the log rules
about bastion count no data as fine.
Bastion's own Alloy probes `https://auth.DOMAIN` through the gateway's wildcard record, so the
LAN proxy's certificate and reachability get the same `Public endpoint down` and `Certificate
expiring` alerts as the edge's. It also probes, from outside, the `fleet.hosts.HOST.publicAddress` of
each host with `fleet.probes`, asking for the first of those hostnames, since the edge's own probes skip its firewall, the country check and CrowdSec; neither probe
resolves the public record, and a home WAN outage fires this one too. `Public endpoint down` ignores the edge's probes while its nginx is stopped during the
night closure ([proxy skill](../proxy/SKILL.md)); an nginx that failed, or is stopped at another hour, still fires it. The rule compares UTC hours, so it adds Toronto's two offsets to
`fleet.night` and covers the closure in summer and winter time. The `alloy-HOST`
check runs `alloy fmt` on every host's Alloy configuration, which catches syntax errors (a missing
trailing comma in a multi-line list) but not unknown arguments or wrong component wiring.

## Alerts

Grafana evaluates the rules in the `Fleet` folder every minute; each is one `fleet.alerts.TITLE` entry
(PromQL, or a LogQL metric query with `datasource = "loki"`, whose value is compared with
its `threshold`; no data counts as fine) in the module of what it watches, or in monitoring.nix when it watches every
host or the stack's own exporters, so dropping a service drops the declaration; the running Grafana keeps the rule until its uid is deleted (below). `Gateway security event` fires on any `UNIFIcategory=Security`
line except a plain firewall block. Everything goes to ntfy's `alerts` topic; `severity=critical` also goes to ntfy at high
priority and to the email of every `grafana-admins` person, through Authelia's SMTP account. The
always-firing `Heartbeat` goes only to the healthchecks.io URL in `grafana/heartbeat-url` about
every 5 minutes (repeat 4 m on a 1 m tick, since a repeat equal to the tick fires every other
tick), so the outside check, period 5 m and grace 10 m, alerts when bastion, Grafana or the
network stops. A job that records its own result writes a `*.prom` file to `fleet.metricsDir`
(persisted), which the node exporter publishes: each restic backup and drill (alert "Restore drill stale") write
`restic_last_success_timestamp_seconds{backup=…}` only after succeeding, because a run that never
starts (its USB disk missing) leaves the unit inactive rather than failed and the timer fresh. `restic-success-seed` writes
the current time for a job with no file yet, so one that never succeeds still goes stale, and
deletes the files of removed jobs.
Provisioning never deletes a rule: a retitled or removed rule's uid, its title in lower case with `-` for spaces, goes in `deleteRules` for one deploy, also when the rule went with its service.

`Server login` watches for compromise, not failure: it fires on every SSH login to a server
except the build account's and a `deploy` login from a workstation's tailnet address, so a deploy
is quiet and any other login stands out; a stolen laptop's deploy key therefore logs in unseen.
`Authelia mail failing` catches a broken SMTP account, which Authelia no longer tests at start
([identity](identity.md)). `VPN tunnel flapping` fires when a PIA watcher restarts its tunnel three times in an hour, since
systemd does not count a `systemctl restart` and the unit never fails. `Cache uploads failing` fires once uploads to the binary cache have kept failing for half an
hour, counting paths the hook could not queue or requeue and paths gone before upload as failures too: niks3's hook retries a refused path at least every 15 minutes, so a 20-minute window stays
full through an outage, and the rule waits 50 minutes so a shorter burst stays quiet. Those uploads otherwise fail silently: builds still succeed and hosts fall back to
cache.nixos.org or a rebuild ([niks3](niks3.md)). `ZFS data errors` is critical: ZED logs a checksum, I/O
or data error, which a scrub or a read can find while the pool stays online and `zpool scrub`
still exits cleanly. A checksum or I/O error on one disk of a redundant pool is repaired from
another copy and points at a failing disk; a `data` error is a block lost for good: reading the
file fails, so the nightly backup leaves it out and fails (`Unit failed`), and its prune is skipped, so retention holds
every snapshot while the backup keeps failing; the last good copy ages out only once backups succeed again without the file, so restore it first, from a snapshot older than the first failure ([backups: Restoring](../backups/SKILL.md#restoring)). The alert clears ten minutes after the last
event while the damage stays, so its one notification is the signal.

[ntfy.nix](../../../modules/services/ntfy.nix) serves `ntfy.` through the LAN proxy to the LAN and the tailnet;
the `alerts` topic needs no login and describes the fleet, an accepted exposure to every client the LAN proxy admits (Home, Kids, the IoT players) and to bastion's own processes through the proxy. Everything is denied by default; `alerts` is readable by anyone who reaches
it, and only the `publisher` user (its token in `ntfy/publisher-token`) may publish. Subscribe on
a phone or desktop to `https://ntfy.DOMAIN/alerts` with no login. Each workstation subscribes
itself: `ntfy-alerts`, a Home Manager user service, shows each alert
as a notification, critical from priority 4 on Linux, and only while the tailnet is up, so alerts
sent while the laptop was off or away reach only the phone. ntfy's message cache lives under
`/persist`, so a phone offline across a bastion reboot still receives
the alerts sent before it, if they are younger than ntfy's 12 h `cache-duration`.

Debug the stack through Grafana's Explore or the Grafana MCP tools first, since an SSH login as
`marcos` raises the `Server login` alert by design: `up` in Prometheus lists every scrape target and its health,
`node_systemd_unit_state{instance="bastion",name=~"(prometheus|loki|alloy|grafana).service",state="active"}`
the stack's units, and `{host="bastion",unit="alloy.service"}` in Loki answers only while Loki is ready.
