# ThinkPad

[modules/hosts/thinkpad/](../../../modules/hosts/thinkpad/) is an Intel ThinkPad on Thunderbolt.
It runs the `desktop` role ([desktop skill](../desktop/SKILL.md)) and `remote-builds`: every build goes over the tailnet to bastion with
`nix-build-ssh-key`, whose public half is `builderKeys.thinkpad` in
[builder.nix](../../../modules/operating/builder.nix). `max-jobs = 0` makes an unreachable bastion fail the build rather than fall back to the laptop.

## Disk, unlock and boot

The NVMe holds the boot partition and the LUKS state partition ([storage.nix](../../../modules/hosts/storage.nix));
the root is wiped at every boot like the servers', and `/home/marcos` survives under `/persist`
([access.nix](../../../modules/operating/access.nix)). There is no disk swap: zram only, and no hibernation.
The TPM2 token also takes a PIN: add `--tpm2-with-pin=yes` to the `systemd-cryptenroll` line of the
[enrollment](SKILL.md#secure-boot-and-tpm-enrollment). Unlike bastion, which stays home, the laptop
travels with the builder key and signed-in sessions on its disk, so the PIN keeps a stolen laptop
locked: PCR 7 alone would hand the key to anyone who boots the genuine signed loader.

A reinstall follows [operating: deploy](../operating/deploy.md#install), opening the old LUKS partition
first; wiping it destroys the old LUKS header and with it everything the old install held.

## School network

The `school-wifi` module ([wifi.nix](../../../modules/desktop/wifi.nix)) joins SenecaNET with the college login, on this host alone.

[network.nix](../../../modules/hosts/thinkpad/network.nix) installs `seneca-vpn`, a wrapper over
`gpclient`, the SSO-capable GlobalProtect client, for Seneca's student portal. `seneca-vpn up` clears
the tailnet exit node, whose policy route outranks the tunnel's, and signs in through the browser, refusing while a tunnel runs;
`seneca-vpn down` disconnects; it and a failed `up` rerun `tailscale-exit-node` and report when no online exit node is set afterwards. A restart of
`tailscaled-set`, as a switch does, also reruns it under a live tunnel; clear the exit node again with
`tailscale set --exit-node=`.

## Fan

[hardware.nix](../../../modules/hosts/thinkpad/hardware.nix) drives the fan with
`services.thinkfan` over thinkpad_acpi. `sudo systemctl stop thinkfan` hands the fan back to the
firmware until the next boot.
