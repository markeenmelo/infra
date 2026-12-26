# Secrets

Only ciphertext enters Git; `.sops.yaml` owns the recipients, one exact rule per file. Who decrypts
and edits a secret: [CLAUDE.md](../../../CLAUDE.md#autonomy).

**Never** paste a decrypted or generated value into chat, a command argument or Nix; commit editor
backups of decrypted files; or add a plaintext placeholder to make a build pass. Removing
ciphertext or a recipient revokes nothing already in Git history: a lost or exposed identity means
rotating every value its files held.

## Identities

- **Operator**: the post-quantum age identity in `~/.config/sops/age/keys.txt` (`&operator`). That file
  may itself be passphrase-encrypted with `age -p`; sops then asks for the passphrase, or reads the
  identities once from `SOPS_AGE_KEY="$(age -d FILE)"`. An encrypted file is one age blob, so adding an
  identity means decrypting, appending and encrypting again; text appended with `>>` makes it unreadable.
- **Hosts**: a post-quantum age key at `/persist/var/lib/sops-nix/key.txt`, which only `enroll` makes,
  for a new host, printing its `age1pq1…` recipient for `.sops.yaml`
  ([secrets.nix](../../../modules/operating/secrets.nix)); a host missing it fails its sops units, so restore it, or
  make one there with `age-keygen -pq` in a root-only 0700 directory, which is a new key (below), and
  deploy once its recipient is in `.sops.yaml` and the files are updated. Hosts decrypt with that key alone, never the
  SSH host key; `sops-install-secrets` reads it from `/persist` directly. A reinstall keeps it: the `install` app
  carries it over ([deploy.md](deploy.md#install)). A new key is a new recipient and `sops updatekeys`
  on every file whose rule names the host, then `sops rotate -i` on each when the old key may be exposed
  ([Editing](#editing)).

## Files

A file's recipients are its rule in `.sops.yaml`; its keys are the `sops.secrets` declared beside
their consumers (`grep -rn sopsFile modules` finds the shared files' readers).

- `hosts/HOST.yaml`: what only that host reads, its `tailscale-auth-key` ([tailnet.md](tailnet.md))
  first; on bastion also every app's and guest's credentials.
- `shared/login.yaml`: `marcos`'s password hash for bastion and the workstations. Inspiron
  and surface each keep a hash of a password of their own in their host file
  ([inspiron](../../../modules/hosts/inspiron/login.nix), [surface](../../../modules/hosts/surface/login.nix)),
  so neither holds the hash that opens sudo elsewhere; edge has no login and holds none.
- `shared/agents.yaml`: the hosted model credentials of the agents guest, and its scope-less
  GitHub token, which reads public repositories alone
  ([guests: agents](../guests/agents.md#credentials)); its Claude token goes to JobOps and MinusPod on bastion, the hermes guest and the reviewer's
  Actions secret, not to the agents guest ([jobops](../services/jobops.md), [minuspod](../services/minuspod.md), [hermes](../guests/hermes.md#credentials)); this is the one list of its holders.
- `shared/github.yaml`: thinkpad's and beast's `nix-access-tokens` line
  ([github-token.nix](../../../modules/operating/github-token.nix)); the agent guest does not hold it.
- `shared/crowdsec.yaml`: the edge bouncer's read-only key ([proxy skill](../proxy/SKILL.md)).
- `shared/livekit.yaml`: the LiveKit API secret, which LiveKit on the edge and Xuxulo on bastion
  share ([services: xuxulo](../services/xuxulo.md)).
- `porkbun/api.yaml`: the Porkbun API pair, for bastion's DNS-01 and the `tofu` app.
- `*/operator.yaml`: operator-only OpenTofu credentials and state passphrases
  ([opentofu skill](../opentofu/SKILL.md)); the `wake` app also reads `oracle/operator.yaml`.

## Delivery

Declare `sops.secrets.NAME` beside its consumer, with `sopsFile` only when it is not the host's own
`hosts/HOST.yaml` (the default, set in [secrets.nix](../../../modules/operating/secrets.nix)), `key` when the SOPS path differs,
`neededForUsers` for a password hash and `restartUnits` for every reader. Delivery is root-owned
0400, or owned by `marcos` for a tool that account runs (asserted in [secrets.nix](../../../modules/operating/secrets.nix)); a unit reads through
`LoadCredential` or the upstream module's `*File` option. A unit that needs a file in its own
format gets a `sops.templates` entry rendered from `sops.placeholder`, so the secrets it
references stay declared; the template is delivered the same way. A program that takes a secret
only from its environment reads such a template as the unit's `EnvironmentFile`, each value
single-quoted, which systemd reads before it drops privileges. systemd keeps everything up to the
closing quote, so a trailing newline stays in the value and a `'` ends it early; such a value needs
`LoadCredential` and a reader that strips it. Secrets and templates are
written by `sops-install-secrets.service`, which sops-nix uses with userborn, before
`sysinit.target`, so units need no ordering on them.

## Editing

```sh
sops edit secrets/shared/login.yaml        # change values; keep keys and recipients
sops updatekeys -y secrets/shared/login.yaml  # after a .sops.yaml rule change
sops rotate -i secrets/shared/login.yaml      # after updatekeys drops a recipient; then change each value with sops edit
```

`updatekeys` rewraps the file's data key for the new recipients and keeps it, so a removed
recipient whose old stanza is in Git history can still unwrap it and read every value written
later with `sops edit`; `rotate` gives the file a new data key, and only values changed after it are
out of that recipient's reach.

Ciphertext edit and consumer declaration land in the same commit. The `secrets` check fails on a
non-sops file under `secrets/`, a plaintext value inside one, a file whose recipients differ from
its `.sops.yaml` rule, and secret material anywhere in the tree.

## New host

A new host's recipient comes from `enroll` ([deploy.md](deploy.md#install)): add its anchor and an
exact `hosts/HOST.yaml` rule, and the host to each shared rule whose file it reads.
Then run `sops updatekeys -y` on each shared file the host now reads, and create its file with
`sops edit secrets/hosts/HOST.yaml`.
