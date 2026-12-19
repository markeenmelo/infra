# MinusPod

[minuspod.nix](../../../modules/minuspod.nix) runs [MinusPod](https://github.com/ttlequals0/MinusPod)
at `podcasts.DOMAIN` through the LAN proxy, on the LAN and the tailnet only
([proxy skill](../proxy/SKILL.md)). It re-serves podcast feeds with the ads cut out: it transcribes
each episode, finds ads by audio cues, learned sponsor patterns and a model, cuts them with ffmpeg
and serves the cleaned feed, which a podcast app (AntennaPod on the phone) subscribes to instead of
the original. Skipping silence is the app's job, not MinusPod's. Podcast hosts see bastion's home
address. A show that only Spotify carries has no feed and cannot go through it.

It is a container, like [JobOps](jobops.md), because nixpkgs neither packages nor configures it.
The image is the newest `X.Y.Z-cpu` release's linux/amd64 manifest fetched by digest into the
store (`dockerTools.pullImage`), about 3 GB, so a boot needs neither Docker Hub nor the tag.
`nix run .#update` moves the pin and its hash. The container runs as the pinned
`minuspod` user with no capabilities, on the host network, and gunicorn listens on loopback only.

Transcription runs Parakeet on bastion's CPU. bastion has no GPU, and Parakeet is upstream's
recommended local backend. Its weights download on first use into `.cache` under the data
directory. On the Pentium's single performance core a long episode takes a while, and the queue
works through new episodes in the background.

The model is Claude on the agents' subscription, through a second container beside it,
[claude-code-openai-wrapper](https://github.com/ttlequals0/claude-code-openai-wrapper) (upstream's documented route
for a Claude subscription), pinned and bumped the same way at its newest `X.Y.Z` tag. It serves an OpenAI-compatible
API on loopback, which MinusPod reaches as its `openai-compatible` provider, and runs each request through the
Claude Code bundled in its image, signed in with `agents/claude-token` (`CLAUDE_CODE_OAUTH_TOKEN`, the token
JobOps and Hermes use, so its calls draw on the same subscription limits). Its background probes, which would spend
that quota, are off. Transcripts are untrusted text, so three layers keep the model from acting on them:
MinusPod never asks for tools, and without that the wrapper passes Claude Code no tools and loads no user or project settings;
the wrapper's `/v1/messages` route, which MinusPod does not use, always grants Bash and file edits with permission
checks bypassed, so MinusPod reaches the wrapper only through a Caddy site on loopback that passes
`/v1/chat/completions` and `/v1/models` and aborts every other path, and the loopback guards admit only Caddy (and
root) to the wrapper's port and only `minuspod` (and root) to Caddy's, so no MinusPod setting, its Anthropic provider
included, can reach `/v1/messages`; the wrapper sets no `API_KEY` of its own; and the same managed policy that seals JobOps ([_claude-sealed-policy.nix](../../../modules/_claude-sealed-policy.nix),
[jobops](jobops.md)) is mounted into it, denying every tool by name whatever a request asks and downgrading a session that asks for
bypass mode, which neither MinusPod's route nor JobOps' plan mode uses. The wrapper bundles its own Claude Code, the one its
`claude-agent-sdk` pin ships, named in the image comment; `update` reads it from the `BUILD_INFO` the image's build
writes and holds a release that moves it until the list is read against the new CLI's tools, as for [JobOps](jobops.md).
The wrapper runs as the image's root, mapped onto an unused range of bastion's uids, so on the host its processes
and sockets belong to no account and the loopback guards that admit root do not admit it; it has no capabilities and
no volume but the policy, so Claude Code's own state stays in the container and goes with it. Because its uids are its own, an nftables table matches its
traffic by them and lets it open connections only to systemd-resolved's stub (the one `resolv.conf` mounted into it)
and to the ranges Anthropic publishes for its API ([IP addresses](https://platform.claude.com/docs/en/api/ip-addresses))
on 443, rejecting everything else: no LAN, tailnet, bastion service or other internet host. Should Anthropic move
the API off those ranges, detection fails until the table follows. DNS queries through the stub still leave, so a
name the model chose to look up is the one channel that remains. The table filters IP only: on the host network the
wrapper still shares bastion's abstract Unix sockets and netlink.

The model id and the provider are only seeds: once MinusPod stores a value under Settings > AI and transcription,
that value wins over the environment, so an instance that ran on another provider is switched there (provider
OpenAI Compatible, with the base URL and model of the container's `OPENAI_BASE_URL` and `OPENAI_MODEL`, any API key). The wrapper checks no key, so the one typed there is a
placeholder; no real key is ever stored in MinusPod, which is why `MINUSPOD_MASTER_PASSPHRASE` is not set.

A second container runs beside it to move the model to Claude on the agents' subscription,
[claude-code-openai-wrapper](https://github.com/ttlequals0/claude-code-openai-wrapper) (upstream's documented route
for a Claude subscription), pinned and bumped the same way at its newest `X.Y.Z` tag. It serves an OpenAI-compatible
API on loopback, for MinusPod's `openai-compatible` provider, and runs each request through the
Claude Code bundled in its image, signed in with `agents/claude-token` (`CLAUDE_CODE_OAUTH_TOKEN`, the token
JobOps and Hermes use, so its calls draw on the same subscription limits). Its background probes, which would spend
that quota, are off. Transcripts are untrusted text, so three layers keep the model from acting on them:
MinusPod never asks for tools, and without that the wrapper passes Claude Code no tools and loads no user or project settings;
the wrapper's `/v1/messages` route, which MinusPod does not use, always grants Bash and file edits with permission
checks bypassed, so MinusPod reaches the wrapper only through a Caddy site on loopback that passes
`/v1/chat/completions` and `/v1/models` and aborts every other path, and the loopback guards admit only Caddy (and
root) to the wrapper's port and only `minuspod` (and root) to Caddy's, so no MinusPod setting, its Anthropic provider
included, can reach `/v1/messages`; the wrapper sets no `API_KEY` of its own; and the same managed policy that seals JobOps ([_claude-sealed-policy.nix](../../../modules/_claude-sealed-policy.nix),
[jobops](jobops.md)) is mounted into it, denying every tool by name whatever a request asks and downgrading a session that asks for
bypass mode, which neither MinusPod's route nor JobOps' plan mode uses. The wrapper bundles its own Claude Code, the one its
`claude-agent-sdk` pin ships, named in the image comment; `update` reads it from the `BUILD_INFO` the image's build
writes and holds a release that moves it until the list is read against the new CLI's tools, as for [JobOps](jobops.md).
The wrapper runs as the image's root, mapped onto an unused range of bastion's uids, so on the host its processes
and sockets belong to no account and the loopback guards that admit root do not admit it; it has no capabilities and
no volume but the policy, so Claude Code's own state stays in the container and goes with it. Because its uids are its own, an nftables table matches its
traffic by them and lets it open connections only to systemd-resolved's stub (the one `resolv.conf` mounted into it)
and to the ranges Anthropic publishes for its API ([IP addresses](https://platform.claude.com/docs/en/api/ip-addresses))
on 443, rejecting everything else: no LAN, tailnet, bastion service or other internet host. Should Anthropic move
the API off those ranges, the wrapper fails until the table follows. DNS queries through the stub still leave, so a
name the model chose to look up is the one channel that remains. The table filters IP only: on the host network the
wrapper still shares bastion's abstract Unix sockets and netlink.

## First password

The API refuses everything until an application password exists. Without
`MINUSPOD_SETUP_TOKEN`, only a direct loopback request without forwarding headers may set it.
Requests through Caddy carry `X-Forwarded-For`, so nobody on the LAN or the tailnet can claim the
instance first. The loopback guard admits only Caddy and root to the port, so another service on
bastion cannot claim it either. The operator sets the password on bastion as root after the first
deploy:

```sh
sudo curl -sS -X PUT http://127.0.0.1:8000/api/v1/auth/password \
  -H 'Content-Type: application/json' --data @-
```

Type `{"newPassword":"…"}` on stdin so the password stays out of argv and shell history, then
sign in at `https://podcasts.DOMAIN/ui/`. Feeds are fetched with the feed keys MinusPod issues, not
with the password.

## Data

`/srv/minuspod`, owned by `minuspod`, holds the SQLite database (feeds, settings, learned sponsor
patterns), the processed episodes and the model cache. It is on the `/srv` backup root
([backups skill](../backups/SKILL.md)) except `podcasts/*/episodes` and `.cache`, which can be
rebuilt.
