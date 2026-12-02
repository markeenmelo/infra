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

