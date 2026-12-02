# Hermes

[hermes.nix](../../../modules/hermes.nix) runs a second guest on bastion, `hermes`, from
[_guest.nix](../../../modules/_guest.nix) like the agents' guest:
cloud-hypervisor, its own /24 on a tap ([_hermes.nix](../../../modules/_hermes.nix)), internet
only, nothing of bastion, the LANs or the tailnet reachable but the home gateway's public address
([agents.md](agents.md) names that limit), no login, journal on the console
and so in `microvm@hermes`'s log. Inside runs
[Hermes Agent](https://github.com/NousResearch/hermes-agent) through upstream's own NixOS
module, from the `hermes-agent` tack pin, which follows the `v0.{version}` tag template in `.tack/pins.toml` that `nix run .#update`
moves to the newest matching tag ([nix skill](../nix/SKILL.md)). Only the module comes
from that pin, so it follows the fleet's nixpkgs. The package is llm-agents' `hermes-agent`, which
numtide's cache serves, so nothing is compiled. It can trail the module by patch releases; an
assertion in hermes.nix holds both to one minor release. Upstream's module renders its config with a
`hermesVenv` only upstream's own package has, so a `shortcut:` in hermes.nix supplies one from
llm-agents' build.

The agent runs shell commands and writes files as its own account inside the guest, and upstream
is plain that only isolation by the operating system holds against a model that turns hostile:
its approval prompts are heuristics. The guest is that isolation. Whatever it holds, a message
or a web page can talk the agent into using or leaking.

- **Reached by:** a Telegram bot, by long polling, so nothing listens. Only the user ids in
  `TELEGRAM_ALLOWED_USERS` are answered; anyone else is ignored without a reply.
- **Model:** `gpt-6-astra` through the `openai-codex` provider, which is the operator's ChatGPT
  subscription, not an API key.
- **Browser:** the fleet's Chromium, named in `browser.executable_path` because upstream's own
  download cannot run on NixOS, with one persistent profile under the agent's home
  (`browser.user_data_dir`), so a site the operator had it sign in to stays signed in. That
  session is one more thing the guest holds: any page the agent reads can steer what it does
  with those accounts.
- **State:** `var.img` on `apps/agents` holds `/var/lib`, with the agent's memory, skills,
  sessions and its refreshed sign-in under `/var/lib/hermes`. Neither snapshotted nor backed up.
  Everything under `/var/lib/hermes` is the agent's to write, so what a page or a message talked it into keeping stays
  until the image goes: deleting `var.img` with the guest stopped starts it empty, the browser's sign-ins included. The record
  `hermes-auth` keeps goes too, so the next start installs `hermes/auth` again, whose refresh
  token is spent once Hermes has refreshed: store a new sign-in first.

## Secrets

Two, in `secrets/hosts/bastion.yaml`, copied into `/run/hermes-secrets` when the guest's virtiofs
daemons start and mounted read-only in the guest before activation, which is when upstream's
module reads them. A change restarts the guest.

- `hermes/env`: lines of `NAME=value`, at least `TELEGRAM_BOT_TOKEN` (from BotFather) and
  `TELEGRAM_ALLOWED_USERS` (comma-separated numeric ids).
- `hermes/auth`: the `auth.json` that `hermes auth add openai-codex` writes. The operator runs
  that once on a workstation, in a throwaway `HERMES_HOME`, follows the device code, and stores
  the file. `hermes-auth` in the guest installs it whenever its content differs from the one it
  installed last, a record it keeps where the agent cannot write, and writes it as the agent's
  account; in between, Hermes refreshes the sign-in itself and keeps it on its disk. The
  refresh token is single-use: the stored copy goes stale after the first refresh, which is
  fine until the sign-in dies and a new one is stored. Never share that login with Codex CLI.
