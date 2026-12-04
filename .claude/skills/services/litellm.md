# LiteLLM

[litellm.nix](../../../modules/litellm.nix) runs a LiteLLM proxy on bastion. It serves one
model, `gpt-6.2-astra`, through LiteLLM's `chatgpt/` provider, which uses the operator's ChatGPT
subscription and not an API key. It listens on `127.0.0.1:4000`. Every request needs the
master key, so it has no `fleet.loopbackGuards` entry: a local process without the key gets a
401. Its state is in `/var/lib/private/litellm`, kept under `/persist`. The ChatGPT sign-in is in
the `chatgpt/` directory there.

## Secrets

Two, in `secrets/hosts/bastion.yaml`. A change to either restarts `litellm`.

- `litellm/chatgpt-auth`: the `auth.json` that LiteLLM's device-code sign-in writes. LiteLLM
  cannot run that sign-in inside the proxy, so the operator runs it once on a workstation, from
  the repository's dev shell. The commands write the file into a throwaway directory, store it
  in sops, and delete the plaintext:

  ```sh
  d=$(mktemp -d)
  CHATGPT_TOKEN_DIR=$d nix shell --impure --expr '(builtins.getFlake (toString ./.)).nixosConfigurations.bastion.pkgs.python3.withPackages (p: [ p.litellm ])' \
    -c python -c 'from litellm.llms.chatgpt.authenticator import Authenticator; Authenticator().get_access_token()'
  jaq -Rs . < "$d/auth.json" | sops set --value-stdin secrets/hosts/bastion.yaml '["litellm"]["chatgpt-auth"]'
  rm -rf "$d"
  ```

  `litellm-seed` installs the file before the proxy starts, but only when its content differs
  from the last one it installed. From then on, LiteLLM refreshes the sign-in itself and writes
  the new tokens back to that file. The refresh token works only once, so the stored copy goes
  stale after the first refresh. That is fine until the sign-in dies; then store a new one.
  This sign-in is LiteLLM's alone: never copy Hermes' or Codex CLI's `auth.json` here, or one
  refresh breaks the other.

- `litellm/master-key`: the key clients send as `Authorization: Bearer`. `forgejo-config` also copies it into the `LITELLM_KEY` Actions secret of `marcos/infra` for the `pr-agent` review job ([Forgejo](forgejo.md)), so a change reruns `forgejo-config`. Generate a new one with
  `printf '"sk-%s"' "$(openssl rand -hex 32)" | sops set --value-stdin secrets/hosts/bastion.yaml '["litellm"]["master-key"]'`.

## Probe

`litellm-probe` asks the model for one word every hour, from its timer only, and logs the model's
answer or LiteLLM's error body. LiteLLM fetches the access token only when it loads the model at
start: if that fetch failed, for a dead sign-in or a network blip at boot or deploy, it drops the
model and answers `no healthy deployments` while the unit stays active. So on a failed answer
the probe restarts `litellm` once and asks again; it runs as a dynamic user, and a polkit rule
lets that user restart `litellm` and nothing else. Each request gets a minute; it is retried for two minutes only while LiteLLM refuses the connection, so every answer is judged on its own body.
It fails, raising the unit failure alert, when the second answer is neither 200 nor a usage limit or an outage, or after
10 minutes: the sign-in is likely dead, and a new one is needed. An answer of 502, 503 or 504, or a 429 that is ChatGPT's own `litellm.RateLimitError`, and in either case not one of the router's `no healthy deployments`, `No deployments available` or `in cooldown` answers, is a usage limit or an outage: the probe logs it and passes, without the restart when it is the first answer. An answer that does not come within the minute is neither: LiteLLM may be hung, so it restarts, and a second one fails. Nothing starts it during a deploy, because a unit that
fails then fails the activation ([deploy](../operating/deploy.md)). The next hourly run clears
the alert.
