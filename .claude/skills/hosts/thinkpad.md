# ThinkPad

[modules/hosts/thinkpad/](../../../modules/hosts/thinkpad/) is an Intel ThinkPad on Thunderbolt.
It runs the `desktop` role ([desktop skill](../desktop/SKILL.md)) and `remote-builds`: every build goes over the tailnet to bastion with
`nix-build-ssh-key`, whose public half is `builderKeys.thinkpad` in
[builder.nix](../../../modules/builder.nix). `max-jobs = 0` makes an unreachable bastion fail the build rather than fall back to the laptop.

## Disk, unlock and boot

The NVMe holds the boot partition and the LUKS state partition ([storage.nix](../../../modules/storage.nix));
the root is wiped at every boot like the servers', and `/home/marcos` survives under `/persist`
([access.nix](../../../modules/access.nix)). There is no disk swap: zram only, and no hibernation.
The TPM2 token also takes a PIN: add `--tpm2-with-pin=yes` to the `systemd-cryptenroll` line of the
[enrollment](SKILL.md#secure-boot-and-tpm-enrollment). Unlike bastion, which stays home, the laptop
travels with the builder key and signed-in sessions on its disk, so the PIN keeps a stolen laptop
locked: PCR 7 alone would hand the key to anyone who boots the genuine signed loader.

A reinstall follows [operating: deploy](../operating/deploy.md#install), opening the old LUKS partition
first; wiping it destroys the old LUKS header and with it everything the old install held.

## School VPN

[network.nix](../../../modules/hosts/thinkpad/network.nix) installs `seneca-vpn`, a wrapper over
`gpclient`, the SSO-capable GlobalProtect client, for Seneca's student portal. `seneca-vpn up` clears
the tailnet exit node, whose policy route outranks the tunnel's, and signs in through the browser, refusing while a tunnel runs;
`seneca-vpn down` disconnects; it and a failed `up` rerun `tailscale-exit-node` and report when no online exit node is set afterwards. A restart of
`tailscaled-set`, as a switch does, also reruns it under a live tunnel; clear the exit node again with
`tailscale set --exit-node=`.

## Fingerprint

[hardware.nix](../../../modules/hosts/thinkpad/hardware.nix) turns `pam_fprintd` on per service, never globally:

- `login` runs it after `pam_unix`. nixpkgs' greetd service is only a substack of `login`, and Noctalia's lock screen
  checks its password through `login` too; with `pam_fprintd` first, every password would wait out the reader (Noctalia
  issue 3277). The greeter starts PAM only on Enter, so a typed password logs in and unlocks the oo7 keyring at once;
  Enter on an empty field (`auth.allow_empty_password`) fails `pam_unix` and asks for a finger, as does a mistyped
  password, which then fails only after the reader times out. A fingerprint login leaves the keyring locked until
  something asks for it. On the lock screen Noctalia already holds the reader, so `pam_fprintd` fails at once there and
  Noctalia's own D-Bus verify does the fingerprint.
- `sudo` and `sudo-i` run it first: a touch is enough, and a password works only after the reader times out (about
  30 s, or at once if no reader is found), which is every time when the lid is shut. fprintd's PAM module is open to
  CVE-2024-37408 (nixpkgs issue 442117): a process without a terminal can start `sudo` and a touch meant for something
  else approves it.

The reader drops off USB on resume from S3 and the running fprintd keeps a dead verify session (nixpkgs issue 432276),
so `powerDownCommands` stops fprintd before each sleep; the first D-Bus call after resume starts a fresh one, and Noctalia
claims the device again. Polkit stays password-only. Prints live in `/var/lib/fprint`, persisted; `fprintd-enroll` as
`marcos` adds one, and `fprintd-list marcos` shows them.

LUKS cannot use the reader: the initrd has no fprintd, and the reader never releases a secret. A FIDO2 key with its own
fingerprint sensor, enrolled with `systemd-cryptenroll --fido2-device=auto --fido2-with-user-verification=yes`, is
the way to a fingerprint at boot.
