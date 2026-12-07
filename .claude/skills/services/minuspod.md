# MinusPod

[minuspod.nix](../../../modules/minuspod.nix) runs [MinusPod](https://github.com/ttlequals0/MinusPod)
at `podcasts.DOMAIN` through the LAN proxy, on the LAN and the tailnet only
([proxy skill](../proxy/SKILL.md)). It re-serves podcast feeds with the ads cut out: it transcribes
each episode, finds ads by audio cues, learned sponsor patterns and a model, cuts them with ffmpeg
and serves the cleaned feed, which a podcast app (AntennaPod on the phone) subscribes to instead of
the original. Skipping silence is the app's job, not MinusPod's. Podcast hosts see bastion's home
address. A show that only Spotify carries has no feed and cannot go through it.

It is a container, like [JobOps](jobops.md), because nixpkgs neither packages nor configures it.
The image is the newest `X.Y.Z-cpu` release's linux/amd64 manifest pinned by digest. It is about
3 GB, so it is not a store path, and podman pulls it again after every boot because its storage
lives in the rolled-back root. `nix run .#update` moves the pin. The container runs as the pinned
`minuspod` user with no capabilities, on the host network, and gunicorn listens on loopback only.

Transcription runs Parakeet on bastion's CPU. bastion has no GPU, and Parakeet is upstream's
recommended local backend. Its weights download on first use into `.cache` under the data
directory. On the Pentium's single performance core a long episode takes a while, and the queue
works through new episodes in the background.

The model is MiniMax, reached through its Anthropic-compatible endpoint. That endpoint returns
the model's always-on thinking as separate blocks, which MinusPod's Anthropic client skips. It uses the agents' MiniMax plan key
([guests: agents](../guests/agents.md#credentials)). bastion decrypts `agents/minimax-api-key` from
`secrets/shared/agents.yaml` into a `sops.templates` env file as `ANTHROPIC_API_KEY`, and a
changed key restarts the container. Its calls draw on the same plan quota as pi in the agents
guest. A leak would let someone spend that quota until the key is revoked in MiniMax's console.
MinusPod reads the key from the environment and stores no copy unless one is typed into its UI, so
`MINUSPOD_MASTER_PASSPHRASE` is not set. The model id and the provider are only seeds: once
MinusPod stores a value under Settings > AI and transcription, that value wins over the
environment.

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
