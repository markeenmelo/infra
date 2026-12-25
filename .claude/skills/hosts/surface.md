# Surface

[modules/hosts/surface/](../../../modules/hosts/surface/) is a Microsoft Surface 3 (not the Pro: Atom
x7-Z8700, 4 GB of memory, eMMC, Marvell Wi-Fi), kept on its charger in a shared room. It is to replace
an Amazon Echo as a voice satellite for Home Assistant; it shows the family dashboard, and voice is not
set up yet. It has one full-size USB port, so a keyboard and a stick do not fit at once without a hub.

It does not import `server`, which brings networkd and refuses the Bluetooth driver.

## Power and display

Booted from a stick, the tablet turned itself off partway through more than one boot, with and
without the i915 driver, and the cause was never found. It has run since with the lid sensor ignored, the power button kept from switching it off and sleep
off, so [hardware.nix](../../../modules/hosts/surface/hardware.nix) keeps all three; if it
goes off again, `journalctl -b -1 -e` holds the last lines before it. `alwaysOn` is false while it is on
trial, so bastion raises no alert when it goes quiet; it turns true once the tablet has stayed up and is sending
telemetry. `nix run .#shutdown -- surface` powers it off, and holding the power button
forces it off.

## Dashboard

[dashboard.nix](../../../modules/hosts/surface/dashboard.nix) boots to Chromium full screen under cage, as the user `kiosk`,
on Home Assistant's Family dashboard; its policy blocks every other site. Whoever stands at the tablet has what that session
has, so it signs in as a Home Assistant user of its own that is not an administrator, once, with a USB keyboard and "Keep me
logged in" ticked; the session lives in the preserved `/home/kiosk`. `?kiosk` in the address hides the sidebar and header on
this tablet alone. The screen's own scale enlarges the page, since Chromium's scale flag shrinks its window
to a quarter of the screen under cage. The host file names bastion's tailnet address for `home.`, since the tablet has no tailnet DNS.
The screen turns off when nobody has touched it for a while, even with the camera playing, and a touch turns it on; that
first touch presses nothing, as cage has no screen to place it on. The power button turns it off or on: logind only sends its
lock signal, which swayidle takes as idle, a second later so that the button's own release does not wake the screen, and not
when that press has just woken it. Holding it for more than a second turns the screen off and on again. The text login on the first terminal is off, since a deploy would start it over the dashboard; Ctrl+Alt+F2 on a keyboard reaches a login prompt.

## Sound

The kernel's entry for this tablet puts the built-in microphones on the codec's IN2P pin, where they record
silence; measured on the tablet, they are on IN2N as digital microphone 1, which the `quirk` option in hardware.nix sets. ALSA's profile for the
card still selects an analog microphone, which picks up only noise, so a recorder has to set `Int Mic Switch` on, both
`Sto1 ADC MIX` ADC2 switches on and the ADC1 ones off, `Stereo1 ADC2 Mux` to DMIC and `Stereo1 DMIC Mux` to DMIC1.

## Unlock and Secure Boot

The TPM2 token takes no PIN, since nobody types one at a wall. This TPM fills only its SHA1 bank of PCRs, so
`systemd-cryptenroll` warns and binds the token to that one
([enrollment](SKILL.md#secure-boot-and-tpm-enrollment)). The passphrase, asked for until the token is
sealed and after a firmware change, needs a USB keyboard. Holding volume up while pressing power opens the
firmware's setup, where Delete All Secure Boot Keys under Secure Boot Control is setup mode.

## Network

It joins MN-IoT with its permanent MAC, which the UniFi project fixes to 192.168.4.18 as the client
`Surface`, with the passphrase from `iot-wifi-psk`. That network has no WPA3, so the profile asks for
`wpa-psk`. Its tag is `tag:satellite` ([opentofu skill](../opentofu/SKILL.md)), and it does not take the
tailnet's DNS (`--accept-dns=false`), since the tag cannot reach bastion's resolver.
