# MinusPod

[minuspod.nix](../../../modules/services/minuspod.nix) runs [MinusPod](https://github.com/ttlequals0/MinusPod)
at `podcasts.DOMAIN` through the LAN proxy, on the LAN and the tailnet only
([proxy skill](../proxy/SKILL.md)). It re-serves podcast feeds with the ads cut out: it transcribes
each episode, finds ads by audio cues, learned sponsor patterns and a model, cuts them with ffmpeg
and serves the cleaned feed, which a podcast app (AntennaPod on the phone) subscribes to instead of
the original. Skipping silence is the app's job, not MinusPod's. Podcast hosts see bastion's home
address. A show that only Spotify carries has no feed and cannot go through it.

It runs through nixpkgs' `services.minuspod` module with a package of our own,
[pkgs/minuspod.nix](../../../pkgs/minuspod.nix), built from a tack pin that follows upstream's releases;
its `shortcut:` says why and when to go back to nixpkgs'. The web UI's npm dependencies are a fixed-output fetch whose hash
`nix run .#update` rewrites after the pin moves. The Python libraries are nixpkgs', not the versions upstream pins,
so read its `requirements.in` when a new version fails at run time. MinusPod updates its own copy of yt-dlp daily while YouTube feeds are on; nixpkgs' refuses to
update itself, so turn automatic updates off in Settings > YouTube there and let `update` move it.

The module keeps its data in `/var/lib/minuspod`, where the unit sees `/srv/minuspod` bind-mounted. It runs as the pinned
`minuspod` user, and gunicorn listens on loopback only. The `minuspod` nftables table lets that
uid reach, on any local address, only DNS and oPodSync; the internet stays open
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

The model is Claude through MinusPod's own Anthropic provider, with an API key of its own from the Console organization that
receives the Max plan's monthly API credits. With the credits spent and none bought, ad detection fails until the next
cycle. Transcripts are untrusted text, but a request is one API call with no agent behind it, so the worst a
transcript can do is mislead the cuts. The key is typed in the UI, under Settings > AI and transcription, and MinusPod stores it, like its
[oPodSync](opodsync.md) password, encrypted with `.encryption_key` in the data directory, which the unit generates when missing: MinusPod makes one itself only on a
fresh install. Losing that file means typing both again.

The model id in the unit (`OPENAI_MODEL`, which seeds every provider's despite its name) and the provider are only seeds: once MinusPod stores a value there,
it wins over the environment.

## Sign-in

MinusPod has no application password, which leaves its API open to whoever reaches the port: Authelia admits
`marcos` alone (`forwardAuth`), and the loopback guard admits Caddy and `podcast-follows`. Never set a password in
Settings, or that service is refused. Podcast apps cannot pass Authelia, so its rules let through reads of the paths they
fetch, feeds, episodes and artwork, which MinusPod's feed keys guard while feed authentication is on in
Settings > Security. The rules list what is open, not what is closed, so a
path a new version adds for the apps needs adding there.

## Data

`/srv/minuspod`, owned by `minuspod`, holds the SQLite database (feeds, settings, learned sponsor
patterns), the processed episodes and the model cache. It is on the `/srv` backup root
([backups skill](../backups/SKILL.md)) except `podcasts/*/episodes` and `.cache`, which can be
rebuilt.
