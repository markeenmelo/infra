# Surface

[modules/hosts/surface/](../../../modules/hosts/surface/) is a Microsoft Surface 3 (not the Pro: Atom
x7-Z8700, 4 GB of memory, eMMC, Marvell Wi-Fi), kept on its charger in a shared room. It is to replace
an Amazon Echo as a voice satellite for Home Assistant, and shows the family dashboard. It has one full-size USB port, so a keyboard and a stick do not fit at once without a hub.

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
The touchscreen's bus locks up at random when it transfers by DMA ("SPI transfer timed out"), and touch is then dead until a restart. So
hardware.nix keeps the kernel from loading the DMA controller's driver, `dw_dmac`, and the bus works without it; a blacklist in modprobe's
configuration would not do, since the bus driver asks for that module itself.
Chromium decodes video on the graphics chip through `intel-vaapi-driver` in hardware.nix, the one driver that knows a chip this old: decoding
Frigate's recordings in software fails, on any machine.

The dashboard's restart button opens the address `reboot:now`, which the policy hands without a question to the `xdg-open` that
dashboard.nix puts first on Chromium's PATH; it knows only that address and restarts the tablet itself, so the button works with the network
down, and nothing outside the tablet can press it. On any other device the button does nothing.

## Sound

The kernel's entry for this tablet puts the built-in microphones on the codec's IN2P pin, where they record
silence; measured on the tablet, they are on IN2N as digital microphone 1, which the `quirk` option in hardware.nix sets. ALSA's profile for the
card has that microphone but selects it by the card's name and would give this tablet an analog one that picks up only noise, so
[voice.nix](../../../modules/hosts/surface/voice.nix) adds the tablet to that list for PipeWire; `alsaucm` run by hand still reads the unpatched profile.

Cage gives the volume keys no meaning, so triggerhappy reads them and moves PipeWire's volume as `kiosk`. The voice program holds
that same volume (`--enable-volume-hardware-sync`), so the keys and the dashboard's slider move together.

## Voice

voice.nix runs [Linux Voice Assistant](https://github.com/OHF-Voice/linux-voice-assistant) as a user service of `kiosk`, so
sound belongs to the dashboard's session. It hears "Hey Jarvis" on the tablet and only then sends sound to Home Assistant, which
does the rest ([Voice](../services/home-assistant.md#voice)). It starts before the microphone exists and exits until it does; systemd
retries. `--wake-model` counts only on the first start: the wake word, volume and sensitivity are then set on its device in Home
Assistant and kept in the preserved `~kiosk/.local/state/voice`.

Home Assistant connects to the tablet, not the other way round, and only bastion may (`fleet.voicePort`). The connection wants the key the
program makes on its first start. Add it once in Home Assistant with the ESPHome integration, the tablet's tailnet address and that port;
it asks for the key, which this prints:

```sh
ssh surface sudo cat /home/kiosk/.local/state/voice/encryption.key
```

## Music

voice.nix also runs Soloist, Spotify's own player, as a user service of `kiosk`: a Spotify Connect speaker named Surface that plays through
PipeWire. Home Assistant picks what it plays ([Music](../services/home-assistant.md#music)). A build stops working 90 days after
Spotify made it, so a tablet that gets no updates for that long goes quiet. Its API key and Spotify login stay in the preserved
`~kiosk/.local/state/soloist`, not in SOPS, and it restarts every half minute until it has the key.

Set it up once. The key comes from the Soloist page of Spotify's developer site, with a Premium account; the first command waits for
it to be pasted, then Enter and Ctrl+D. The second opens the tablet's firewall to its Wi-Fi, since Spotify picks a random port for pairing:

```sh
ssh -t surface sudo -u kiosk soloist setup-api-key --data-dir /home/kiosk/.local/state/soloist
ssh -t surface sudo nft insert rule inet nixos-fw input-allow iifname wlp1s0 accept
```

Then pick Surface among the speakers in the Spotify app, on the home Wi-Fi, and close the firewall again by restarting the tablet.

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

The Wi-Fi chip's firmware can fail to wake from power saving; the driver then fails to reset it and crashes the kernel's
worker, which leaves the tablet running without a network until a restart. So NetworkManager keeps power saving off, and
hardware.nix has the kernel restart the tablet after any such crash. The crash's log is in `/var/lib/systemd/pstore` until the next restart.
