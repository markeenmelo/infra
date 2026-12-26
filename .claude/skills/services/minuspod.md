# MinusPod

[minuspod.nix](../../../modules/minuspod.nix) runs [MinusPod](https://github.com/ttlequals0/MinusPod)
at `podcasts.DOMAIN` through the LAN proxy, on the LAN and the tailnet only
([proxy skill](../proxy/SKILL.md)). It re-serves podcast feeds with the ads cut out: it transcribes
each episode, finds ads by audio cues, learned sponsor patterns and a model, cuts them with ffmpeg
and serves the cleaned feed, which a podcast app (AntennaPod on the phone) subscribes to instead of
the original. Skipping silence is the app's job, not MinusPod's. Podcast hosts see bastion's home
address. A show that only Spotify carries has no feed and cannot go through it.

It runs through nixpkgs' `services.minuspod` module with a package of our own,
[pkgs/minuspod.nix](../../../pkgs/minuspod.nix), built from a tack pin that follows upstream's releases:
nixpkgs' package lags behind the release that brought the gPodder sync [oPodSync](opodsync.md) needs, and has no Parakeet or
yt-dlp. Go back to it once it has all three. The web UI's npm dependencies are a fixed-output fetch whose hash
`nix run .#update` rewrites after the pin moves. The Python libraries are nixpkgs', not the versions upstream pins,
so read its `requirements.in` when a new version fails at run time. MinusPod updates its own copy of yt-dlp daily while YouTube feeds are on; nixpkgs' refuses to
update itself, so turn automatic updates off in Settings > YouTube there and let `update` move it.

The module keeps its data in `/var/lib/minuspod`, where the unit sees `/srv/minuspod` bind-mounted. It runs as the pinned
`minuspod` user, and gunicorn listens on loopback only. The `minuspod-claude` nftables table lets that
uid reach, on any local address, only DNS, the wrapper's Caddy site and oPodSync; the internet stays open
for feeds and audio. A system call the sandbox refuses returns an error instead of killing the process, since
yt-dlp's Deno probes for some it can do without.

Transcription runs Parakeet, upstream's recommended local backend, on bastion's CPU. Its weights
download on first use into `.cache` under the data directory. On the Pentium's single performance
core a long episode takes a while, and the queue works through new episodes in the background.
MinusPod cannot use the iGPU itself: upstream's
[OpenVINO route](https://minuspod.app/docs/transcription-openvino/) is a container, OpenVINO
Model Server, running Whisper large-v3-turbo with a hand-written graph for word timestamps, reached
as a remote API. It was declined: the iGPU is small and already carries Frigate's detection,
Jellyfin and Immich, and a late episode costs nothing. Revisit it if the queue falls behind new
episodes.

The model is Claude on the agents' subscription, through a second service beside it,
[claude-code-openai-wrapper](https://github.com/ttlequals0/claude-code-openai-wrapper) (upstream's documented route
for a Claude subscription), built by [pkgs/claude-code-openai-wrapper.nix](../../../pkgs/claude-code-openai-wrapper.nix) from its own release pin,
with upstream's tests run against nixpkgs' libraries. It serves an OpenAI-compatible
API on loopback, which MinusPod reaches as its `openai-compatible` provider, and runs each request through
Claude Code, signed in with `agents/claude-token` (`CLAUDE_CODE_OAUTH_TOKEN`, the shared token
[secrets.md](../operating/secrets.md) lists, so its calls draw on the same subscription limits). Its background probes, which would spend
that quota, are off. Transcripts are untrusted text, so three layers keep the model from acting on them:
MinusPod never asks for tools, and without that the wrapper passes Claude Code no tools and loads no user or project settings;
the wrapper's `/v1/messages` route, which MinusPod does not use, always grants Bash and file edits with permission
checks bypassed, so MinusPod reaches the wrapper only through a Caddy site on loopback that passes
`/v1/chat/completions` and `/v1/models` and aborts every other path, and the loopback guards admit only Caddy (and
root) to the wrapper's port and only `minuspod` (and root) to Caddy's, so no MinusPod setting, its Anthropic provider
included, can reach `/v1/messages`; the wrapper sets no `API_KEY` of its own; and the same managed policy that seals JobOps ([_claude-sealed-policy.nix](../../../modules/_claude-sealed-policy.nix),
[jobops](jobops.md)) is mounted into it, denying every tool by name whatever a request asks and downgrading a session that asks for
bypass mode, which neither MinusPod's route nor JobOps' plan mode uses. Its Claude Code is Anthropic's binary at the version
the module names, which is the one the policy is checked against, not the one upstream's `claude-agent-sdk` pin bundles. It moves by hand, as [JobOps'](jobops.md) does.
The wrapper runs as its own user, `minuspod-claude`, in a root that holds nothing of bastion but the store paths it needs
(systemd's `confinement`), its `resolv.conf`, the certificate bundle and the policy. Claude Code's own state is in the unit's
private `/tmp` and goes when it stops. An nftables table matches its
traffic by uid and lets it open connections only to systemd-resolved's stub (the one `resolv.conf` mounted into it)
and to the ranges Anthropic publishes for its API ([IP addresses](https://platform.claude.com/docs/en/api/ip-addresses))
on 443, rejecting everything else: no LAN, tailnet, bastion service or other internet host. Should Anthropic move
the API off those ranges, detection fails until the table follows. DNS queries through the stub still leave, so a
name the model chose to look up is the one channel that remains. The table filters IP only: the wrapper still shares
bastion's abstract Unix sockets.

The model id and the provider are only seeds: once MinusPod stores a value under Settings > AI and transcription,
that value wins over the environment, so an instance that ran on another provider is switched there (provider
OpenAI Compatible, with the base URL and model of the unit's `OPENAI_BASE_URL` and `OPENAI_MODEL`, any API key). The wrapper checks no key, so the one typed there is a
placeholder. The one real credential MinusPod stores is its [oPodSync](opodsync.md) password, encrypted with
`.encryption_key` in the data directory, which the unit generates when missing: MinusPod makes one itself only on a
fresh install. Losing that file means typing the password again.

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
