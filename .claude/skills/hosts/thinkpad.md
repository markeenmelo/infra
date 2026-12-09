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
`seneca-vpn down` disconnects; it and a failed `up` rerun `tailscale-exit-node`. A restart of
`tailscaled-set`, as a switch does, also reruns it under a live tunnel; clear the exit node again with
`tailscale set --exit-node=`.

## Fingerprint

fprintd runs with its PAM module off ([hardware.nix](../../../modules/hosts/thinkpad/hardware.nix)): Noctalia's lock screen
reads the reader itself over D-Bus and checks the password through the `login` PAM service, so `pam_fprintd` in that
service would hold every password unlock until its timeout (Noctalia issue 3277). The greeter, sudo and polkit stay
password-only. Prints live in `/var/lib/fprint`, persisted; `fprintd-enroll` as `marcos` adds one, and
`fprintd-list marcos` shows them.
