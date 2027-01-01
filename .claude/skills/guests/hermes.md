# Hermes

[hermes.nix](../../../modules/guests/hermes.nix) runs the guest `hermes` as `microvm@hermes` on bastion, built the
way [agents.md](agents.md) describes for `agents` (cloud-hypervisor, userborn, the secrets share, from [_microvm-guest.nix](../../../modules/guests/_microvm-guest.nix)), except that a
deploy that changes it restarts it, with upstream's `services.hermes-agent` module from the `hermes-agent` pin and the package from `llm-agents`, whose heavy part its cache serves ([nix skill](../nix/SKILL.md)).
Its tap's /24 is shared only with bastion, and the `hermes` nftables table lets it reach the internet alone and
nothing reach it but bastion itself. It joins the tailnet as `tag:hermes`
([main.tf](../../../opentofu/tailscale/main.tf)): admin clients reach its port 22, which its firewall opens on the
tailnet interface alone, and it reaches bastion's port 443, the LAN proxy, for the names `reaches` lists in
hermes.nix, resolved to bastion's tailnet address in its hosts file; the proxy aborts every other name from the
guest's pinned tailnet addresses, as for the agents guest ([agents.md](agents.md)). Through the edge, its internet access reaches every public app as well. Its key is `hermes/tailscale-auth-key` in
`secrets/hosts/bastion.yaml`, moved from the `enrollment_keys` output like the agents guest's and read only while
`state.img` holds no login. Its images sit beside the agents guest's on `apps/agents`, which is not
snapshotted between backups; the nightly restic runs ([backups](../backups/SKILL.md)) take `state.img` from their
own snapshot while the guest runs, as after a power cut, with its memory, sessions, sign-ins and tailnet node, and
leave the agents guest out. What the agent writes there outlives a restart and comes back with a restore, so code
it was steered into writing runs again with the gateway's Claude token and every bot's keys in reach. Each start empties
`plugins/model-providers` down to the declared provider (hermes.nix's `preStart`), since Hermes imports every
provider it finds there; nothing resets the rest: the `mcp_servers` entries in `config.yaml` (below), the other
directories under `/var/lib/hermes/.hermes/plugins`, all of `/var/lib/hermes/.hermes/profiles` (the bots' plugins, cron jobs, skills and memory), Hermes's cron jobs, and user units under the `hermes` user's
`~/.config/systemd/user`, which upstream's lingering starts. After a session that read something hostile, those
are what to read on the guest and delete.

## Web UI and the apps

The gateway's Webapp is `https://hermes.DOMAIN` through the LAN proxy ([proxy skill](../proxy/SKILL.md)), from
the LAN and the tailnet; the Hermes mobile app connects to that address as a self-hosted server, so the phone needs
Tailscale on away from home. Authelia's forward auth stays off: the
app cannot pass a login wall in front of the Webapp. Hermes's own sign-in is the gate instead, self-hosted OIDC
against Authelia with the `hermes` client, which admits `marcos` alone with two factors
([services: identity](../services/identity.md)), since everyone who signs in acts as its one owner. It asks for `offline_access`, so the Webapp and the apps refresh their sign-in with a rotating refresh token, under OpenCloud's six-month `sync` lifespan and Hermes's own 30-day cookie, instead of falling back to Authelia's session, which a restart of Authelia ends. A loopback
guard on the tap keeps bastion's processes other than Caddy off the port. The Webapp trusts bastion's tap address for forwarded headers and accepts only its public host name.

## The orchestrator

`orchestrator` (Atlas) is the bot to talk to: it passes work to the others with Hermes's `message_agent` and brings back their
answers. It has no shell, web, files, MCP servers or keys, so beside that tool it has only what every bot here
gets: questions to the person, its own to-do list, its memory and a search of its own chats. Hermes offers the tool only in the chat titled `Bot Chat`, and only where
`agent.bot_mode_protocol` is on: hermes.nix turns it off for every other bot, which can still receive a message and answer it but
not start one. What a bot answers lands in Atlas's chat, health details included, where a later chat can find it, and Atlas could save it to memory or pass it on to a bot with a shell;
only [its instructions](../../../assets/hermes-orchestrator-soul.md) say not to.
It also carries text the other way: an event or a recipe that steers Tempo's or Basil's answer can reach the jobs bot's shell as a request from Atlas, and only the two
bots' instructions stand between. An `ask` rule on `message_agent` would be a real barrier, at a card for each message.

`faces` in hermes.nix names every bot, and `assets/hermes-BOT.svg` is its picture. Each start writes both into the
profile over what the app set, though a phone may keep showing a picture it has cached. A chat keeps the instructions it started
with, so a change to them shows in a new one.

The main agent, which a new chat opens, is a general assistant outside the team: hermes.nix gives it no name, picture, instructions or
app of the operator's. Hermes still lists it as `hermes` among the bots Atlas can message, and only Atlas's instructions say not to.

## The calendar bot

`calendar` (Tempo) keeps the calendar and to-dos through the `hermes-baikal` plugin ([below](#tools)), which it alone loads, with its instructions in
[hermes-calendar-soul.md](../../../assets/hermes-calendar-soul.md) and a web search that opens no page. It is built like the health bot
below, with no shell, files, browser or scheduling. An event's text can steer it into changing the calendar or sending details out in a search.

It also edits the operator's Google calendars, the family's included, through Hermes's hosted `googlecalendar` connector, the operator's choice over a
self-hosted server: Nous holds the Google sign-in, and every call and event passes through its gateway. The bot needs the `connections` toolset for it, which
the other bots lack; its `manage_connections` could also install an MCP server, a command run as the gateway's user, so a rule denies that action. Any other app
connected to the same Nous identity is within its reach too. hermes.nix turns the connector off for the main agent, which reads web pages, though its shell
could turn it back on. Google Calendar can hold invitations from strangers, and Google emails whoever is added to an event, so an instruction hidden in one could have the bot send
calendar details to an outsider. Only its instructions stand against that: inviting does not ask, by the operator's choice below. To connect it, ask Tempo in its chat and open the link it returns; the free Nous identity this creates and its token live on `state.img`. Revoking it
means removing Hermes in the Google account's security settings. The connector's tool names come from the gateway and are in no pin, so the approval patterns for its deletes, clears and
sharing changes, and for the batches and `cancelled` status that also delete, are checked against the names and arguments `tool_search` lists in Tempo's chat.

## The health bot

`health` is a second Hermes agent, a profile under `HERMES_HOME/profiles/health`, served by the same gateway
(`gateway.multiplex_profiles`) and picked in the Webapp and the apps. It plans meals and keeps the shopping list in Mealie and the
diary in SparkyFitness, on a cheaper model (`botConfigs` in hermes.nix), with its instructions in
[hermes-health-soul.md](../../../assets/hermes-health-soul.md). The gateway's `preStart` creates the folders a Nix-managed Hermes
requires but does not create itself, since without them the gateway parks the bot, and writes its `config.yaml` and `SOUL.md` whole at
each start, so a setting changed in the app lasts until then; its chats and memory stay. It shares the
gateway's Claude login, and its own keys, `hermes-health-env`, reach it as a systemd credential its `.env` links to, so
`state.img` holds neither and the gateway's environment lacks the Mealie one. Its built-in tools are the allowlist
`platform_toolsets`, with no shell, file, code or browser among them, nor scheduling, since a job picks its own tools and only `disabled_toolsets` limits those, and its web search returns results without opening pages. What it reads can still steer
it into sending health data out in a web or shop search, or in the address of a recipe import. A profile is not a sandbox: the main agent's shell runs as the same user and can read those keys.

Mealie's server is [mealie-mcp.nix](../../../pkgs/mealie-mcp.nix), run over stdio with the recipe, shopping and meal plan tools. It acts
as the person whose token it holds, in their household.

Prices come from two unofficial servers, neither signed in to an account. [walmart-ca-mcp.nix](../../../pkgs/walmart-ca-mcp.nix) reads
Walmart.ca through a Chromium on a virtual display, patched by its library to pass Walmart's bot check, so Walmart may block it; hermes.nix
lists the read-only tools of both, which leaves out Walmart's cart, orders and time slots. Its profile, `/var/lib/hermes/walmart`, keeps the cookies
that check sets, and its HTTP cache sits on `/tmp`. [instacart-ca-mcp.nix](../../../pkgs/instacart-ca-mcp.nix) reads other shops' prices, marked up at some of them, from Instacart's
private API by query hashes that Instacart's site can retire: its patch names the shops and places them at Toronto's City Hall, and keeps upstream's Vancouver `zoneId`, which a search needs but which changes no price. Its browser starts at the
first lookup and stays until the gateway restarts, while Walmart's closes after ten idle minutes. Both packages keep Chromium's sandbox, which
upstream turns off, since the gateway's user can read every token. Neither upstream tags releases, so read the code before moving either pin.

## The jobs bot

`jobs` is built the same way, on the main agent's model, with its instructions in
[hermes-jobs-soul.md](../../../assets/hermes-jobs-soul.md) and JobOps, which the main agent lacks. Unlike the health bot it has the `terminal` toolset, since JobOps
has no MCP server for its own data and the `jobops` skill calls its API with `curl`, so a posting that steers it can run commands as the gateway's user,
which reaches everything the main agent does. `terminal.env_passthrough` hands its shell the three `JOBOPS_*` values of `hermes-jobs-env`: a
profile's `.env` never enters the process environment, and Hermes passes on only the names listed there. It also has the `cronjob` toolset, so it can run a saved search on a schedule asked for in its chat, and Hermes shows a card before it saves or changes one. The schedule lives in the bot's profile on `state.img`, not in Nix, and its hours are the guest's `time.timeZone`. Hermes withholds the tool from a scheduled run, though the bot's shell can still leave cron jobs or user units behind.
It opens postings in [Camoufox](#camoufox), signed out; only its instructions stop it from signing in or submitting a form.

## Tools

The MCP servers are SearXNG from the agents' ([_mcp.nix](../../../modules/guests/_mcp.nix), [agents.md](agents.md)), SparkyFitness, Mealie, Walmart and Instacart for the health bot alone, and JobOps for the jobs bot alone.
SparkyFitness is sent `agents/sparkyfitness-key`, a full-access API key of the operator's
account, so the bot can log, edit and delete its entries and goals, and so can a prompt injected through anything
it reads; that health data goes to the model's provider.
JobOps's OJCP endpoint (`https://jobops.DOMAIN/ojcp/mcp`, [services: jobops](../services/jobops.md)) adds a
read-only live job search that holds no credential and reads nothing from the JobOps database; its queries go to
FreeHire from the PIA namespace. Everything else in JobOps goes through its REST API, which the `jobops` skill
([hermes-jobops-skill.md](../../../assets/hermes-jobops-skill.md), installed under the jobs bot's `skills`) teaches:
it signs in as `marcos` with `JOBOPS_PASSWORD_BASE64` and `curl` once per terminal command, whose token it
revokes when the command ends: Hermes's local terminal runs each command in a fresh `bash` and carries over only
exported variables, which the token is not. Each request gives up after 30 seconds, so a slow JobOps fails the
command and still revokes the token; a command the terminal kills at its own timeout first leaves its token live
for the day it lasts. JobOps has no API keys
or scopes, so that is the whole account, settings, connected Gmail, backups and database routes included, and the
LAN proxy does not narrow it: a prompt injected through anything Hermes reads can change or wipe the job search
and start runs that spend the API credits. No route returns JobOps' Anthropic key, but one that points the
provider at another address makes JobOps send it there, wherever the key is stored, so the spend limit of the key's workspace is what bounds a stolen one. The skill lists the API at JobOps's pinned release, so a JobOps
update is checked against it.

The bots work without asking, by the operator's choice. `approvals.tools` in hermes.nix keeps a card only for what cannot be entered again in a moment: deleting
an event or to-do, a recipe or a shopping list, clearing or sharing a Google calendar, and SparkyFitness's deletes and merges of foods, plans, photos, medications and definitions; deleting one diary entry
does not ask. SparkyFitness's rules match the `action` argument, and it also takes a call with no `action`, guessing one from the fields or from a nested one's name, which no rule
matches: they catch a mistake, not an attack. Where nobody can
answer, as in a cron job, the call is blocked; a card raised by work Atlas passed on waits in the other bot's own chat. It covers tool calls alone: the agent's shell runs as the gateway's
user, so a command that takes a token from the gateway's environment or a bot's `.env` and calls the API itself is not asked about.
The strictest matching rule wins, so asking on every tool but the reads is not possible and a write tool the list does not
name runs unasked: a `hermes-baikal`, `mealie-mcp` or SparkyFitness update is checked against the list, and one of the two price servers against its `tools.include`.

Each boot deep-merges the declared servers into `/var/lib/hermes/.hermes/config.yaml` and deletes none, and `hermes mcp remove`
saves nothing while NixOS manages Hermes, so a server dropped from hermes.nix keeps starting until its entry under
`mcp_servers` is deleted from that file on the guest; the gateway drops it at its next restart. The same goes for any
other key dropped from hermes.nix, an `approvals.tools` pattern included. A bot's `config.yaml` and `SOUL.md` are written whole, so nothing lingers there, but its `profile.yaml` is merged, so a name dropped from `faces` stays.

The calendar is the `hermes-baikal` plugin (the pin of that name, from Hermes's catalog): its tools read, create,
change and delete events and todos in the operator's Radicale home through OpenCloud's proxy at `cloud.DOMAIN`
([services: calendar](../services/calendar.md)), `family` included, which every account shares. The plugin has
no contact tools. It runs inside the gateway, which can read every token here, so its code is read before each pin move: at the pinned release it reads only the `BAIKAL_*` variables, sends only through one HTTP client bound to the configured origin, and runs no subprocess, `exec` or socket of its own.

The `extras` override in hermes.nix replaces the package's optional dependencies with a chosen list, which rebuilds only
its wrapper: the Anthropic SDK and MCP stay; the hosted web search backends (Exa, Firecrawl, Parallel), which SearXNG replaces, the chat platforms (Telegram,
Discord, Slack, Matrix, Feishu), speech (local speech-to-text and the Edge and ElevenLabs voices), the cloud terminal
backends and the AWS, Azure and FAL clients, which this guest does not run, are left out, so adding one means adding its extra in hermes.nix. With speech gone, hermes.nix also disables the `tts` toolset and `stt`, so bringing a speech extra back means re-enabling them. The gateway's own HTTP stack (aiohttp,
FastAPI, uvicorn) is a core dependency on its Python 3.14, not part of any extra.

`College` in the same home is a copy of the Blackboard calendar feed. A timer on bastion fetches the feed
(`hermes/blackboard-ical-url`, a private link that reads the whole course calendar) every hour and, when it changed
beyond its `DTSTAMP` lines or `College` is gone, uploads it over the collection, which Radicale takes as a replacement
of every event and property (clients then sync it whole), then names it again. An event or color set there, by Hermes
or a phone, lasts until the feed next changes; a failed fetch, or a page that does not start as a calendar, fails the unit
and leaves the last copy (`systemctl status hermes-college-calendar` on bastion), which the `Unit failed`
alert reports. Event text comes from course staff and reaches the model
like any page the browser reads.

## Phone notifications and the browser

The `hermes-mobile-app-connector` plugin, from the `hermes-official-plugins` pin, pairs the mobile app for push
notifications (Settings → Notifications → Set up notifications in the app). Each bot loads its own copy and is paired on its own,
so after adding a bot, tap Repair there. Hermes posts them to the push relay the
pairing names, with previews encrypted end to end, so the relay and Google see only that a notification went out.
The same plugin would let Hermes ask the paired phone for its calendar, reminders, health, contacts, location and alarms;
hermes.nix disables that `mobile_device` toolset, because a page the browser reads could steer it and send the results out. Like `hermes-baikal`, it runs inside the gateway with every token, so its code is read
before each pin move, which hermes.nix forces when the `hermes-agent` pin's catalog moves the Claude provider below, the commit it asserts the pin matches: at the pinned revision it reads only its own `HERMES_MOBILE_PUSH_*` settings, its `push` block in `config.yaml`, the session context and whether another bot's profile is paired, posts
only to the paired relay URL (`/notify`, `/activity`, `/devices/ID/wake`, https required), and runs no
subprocess, `exec` or socket of its own.

Hermes's own screen, an Xfce desktop on TigerVNC, is started with
`hermes computer-use screen start`, and Hermes stops it when idle. It listens on a Unix socket alone and is watched or
taken over through the gateway's sign-in. Its packages are in hermes.nix, since Hermes's Install button knows only apt,
dnf and pacman; when it reports one missing after a pin move, compare them with `REQUIRED_BINARIES` in upstream's
`bots/desktop/runtime.py`. Its log is `/var/lib/hermes/.hermes/bot-desktop/launcher.log`.

The browser is nixpkgs' Chromium, headless, started by Hermes for a session, with one profile kept in
`/var/lib/hermes/browser`, so a site Hermes signs in to (Kijiji, say) stays signed in across sessions and restarts,
and whatever reads a page can act as that account there. It browses from the guest's internet access and its tailnet node, so it
reaches what the guest does: the internet and bastion's LAN proxy, not the LANs. Its HTTP cache sits on `/tmp`,
capped by `chromium_args`; cookies and site storage stay in the profile on `state.img` (`df -h /var/lib`). Kijiji has no API and its terms forbid automated use, so posting through the browser risks the
account.

### Camoufox

For sites that turn Chromium away, `camofox-browser` ([camofox-browser.nix](../../../pkgs/camofox-browser.nix)) serves JobOps' Camoufox ([jobops](../services/jobops.md)) on the guest's
loopback, and the `camofox` plugin from the `hermes-official-plugins` pin gives an agent its `browser_*` tools. It runs as its own user, away from the gateway's tokens, and
`IPAddressDeny` keeps it off bastion, the tailnet and the LANs, which the main agent's Chromium can reach. The guest's loopback stays open to it, since the server answers the plugin there: that API takes no key and checks no `Host`, so a hostile page
could reach it by DNS rebinding and drive the other open sessions, all signed out, while the Claude relay below wants a random path made for each turn. Each session starts signed out and its profile sits on `/tmp`, so a site that needs a
sign-in belongs in the main agent's Chromium. It leaves from the home address, unlike JobOps' own scraping. At its first start the server downloads its fingerprint model, kept under `/var/lib/camofox-browser`, and its crash reports are off.

The main agent and the jobs bot have it: both already have a shell, so it opens no new way out, and boards and company sites are what the jobs bot reads. The health, calendar and orchestrator bots do
without, since none can open a page today and a page address is a way to send out the health, calendar and chat details they hold; the health bot's shops have servers of their own.

`browser.cloud_provider = "local"` is set for both because Hermes otherwise takes a `CAMOFOX_URL` in an unversioned config for a setup from before the plugin, and turns off Chromium for the main agent
and Camoufox for the jobs bot. The plugin runs in the gateway, so it is read before each pin move like the connector above: at the pinned revision it reads its own `CAMOFOX_*` variables
and the config, connects only to `CAMOFOX_URL`, keeps long pages and screenshots under the profile's `cache/`, and has the model describe a screenshot. The package's check opens a page through the server's own Playwright, so a server release that cannot drive the pinned Camoufox fails there.

## Credentials

Bastion renders `hermes-env` from the Claude token (as
`CLAUDE_CODE_OAUTH_TOKEN`, below), and `hermes-calendar-env` for the calendar bot from
`hermes/caldav-token`, an OpenCloud app token of `marcos`, which OpenCloud accepts on every route: whatever
holds it can read, change and delete that account's files, contacts and shares as well as its calendars. From the guest, the LAN proxy admits it only on `cloud.`'s CalDAV paths (`paths.cloud` in hermes.nix's `fleet.web.clients` entry), so only a copy taken out of the guest reaches the rest. `hermes-health-env` holds the health bot's two keys: the SparkyFitness key (`agents/sparkyfitness-key`, which only that bot is given despite its path) and
`hermes/mealie-token`, an API token made in Mealie under the user's profile and stored like the app token below. `hermes-jobs-env` holds
`hermes/jobops-password-base64`, the password of `marcos`'s JobOps account in base64, since an env file's parser can alter quotes, backslashes and edge whitespace in a
plain value (changing it in JobOps means storing it again as the app token below, with `base64 -w0` before `jaq`,
under `["hermes"]["jobops-password-base64"]`). Bastion copies the four files into the secrets share as root's; the
gateway reads `hermes-env` as its environment, which MCP servers and plugins take their `${VAR}` values from, and a changed
secret restarts the guest. To create or replace
the app token, create one in OpenCloud's settings and store it:

```sh
read -rs t && printf %s "$t" | jaq -R . |
  sops set --value-stdin secrets/hosts/bastion.yaml '["hermes"]["caldav-token"]'; unset t
```

hermes.nix sets the default model, provider and effort (`settings.model`, `settings.agent`) and the cheaper model that writes
chat titles and compresses long chats (`settings.auxiliary`), all on the subscription, merged into `config.yaml` at each boot, so a
model picked in the app or with `hermes model` lasts until the guest restarts. The models are Claude's aliases,
which the plugin resolves to what the pinned `claude` last answered for them (recorded per binary under `.hermes/plugin-data`, read once at start), or from its own table until
`claude` has answered, so a new model arrives with a move of the `llm-agents` pin or the plugin's and a gateway restart. Claude runs on the agents' subscription through the `claude-subscription-directsdk` plugin from the
`hermes-official-plugins` pin, picked as "Claude Code (subscription)" (provider
`claude-subscription-directsdk-experimental`). Each turn starts llm-agents' `claude` (named by
`CLAUDE_SUBSCRIPTION_DIRECTSDK_COMMAND`) with `CLAUDE_CODE_OAUTH_TOKEN`, with no tools
and an MCP server that refuses every call, so Hermes still runs every tool; the plugin relays the one request through
a listener on 127.0.0.1 to api.anthropic.com. The plugin would also run `claude update` once per plugin version,
installing a Claude Code no pin names; `DISABLE_AUTOUPDATER` in the gateway's environment makes the plugin skip it, and `DISABLE_UPDATES` makes `claude` refuse any update. It drops Anthropic API keys from the child's environment, and the
credential names Hermes's own child-environment policy lists, which spares `CLAUDE_CODE_OAUTH_TOKEN`; a token that policy does not
name still reaches the child, where a tool-less `claude` has no way to use it. Turns
draw on the same plan as the token's other holders ([operating: secrets](../operating/secrets.md)) and the agents guest, at up to four `claude` processes of
about 250 MB each. Hermes's built-in `anthropic` provider reads the same variable: picking it instead bills the
account's extra usage, not the plan. The token sits in the gateway's environment, and Hermes passes it on
to the agent's shell on purpose, so the agent can run any Claude Code, tools included, on the plan, and what it reads can
steer it into leaking the token. Revoking it cuts off its other holders too; the agents guest signs in on its own session. Hermes
imports a provider plugin from `plugins/model-providers/` without `plugins.enabled`, through a copy it moves into
place, which fails on a read-only store tree, so the gateway's `preStart` copies this one there writable at each start
rather than `extraPlugins` linking it. It is
read before each pin move like the connector above. The assertion that stops a pin move names all three plugins, but it
compares the pin with this plugin's catalog commit alone, since its table is the models' fallback: a move of the connector's or `camofox`'s
commit in the catalog goes unnoticed until then.
