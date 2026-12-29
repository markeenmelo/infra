# Frigate

[frigate.nix](../../../modules/services/frigate.nix) serves the NVR at `frigate.` through the LAN proxy
only ([proxy skill](../proxy/SKILL.md)); it is not public. Frigate's own login is off: Authelia admits `marcos` (`forwardAuth`) and, as a viewer without a sign-in, the operator's phone (below); `role_map` makes
whoever it names in `people` Frigate's admin.
The empty `appendConfig` drops the RTMP listener the upstream nginx config adds. The loopback ports behind
nginx's 8971 (nginx's unauthenticated 5000, Frigate's API, go2rtc's API and RTSP) refuse every local
user except `frigate` and `nginx`, by an nftables output rule, so another service on bastion
cannot reach the cameras or Frigate's admin API. Home Assistant is the exception: `hass` may reach 5000, which acts as
Frigate's admin without a login, and RTSP, so whoever signs in to Home Assistant can see the cameras. The start page also shows the last
detections, to whoever it admits: its unit reaches 8971 without Authelia's headers, which makes it a viewer ([homepage.md](homepage.md)). Frigate's
events reach it over Mosquitto, which listens on loopback without a password and admits only `frigate` and `hass`
by the same rule; it keeps no state, since Frigate publishes again when it reconnects.

The Tapo C120 sits on the Cameras VLAN, which bastion may reach on RTSP and ONVIF and which has
no internet. go2rtc pulls its main and sub streams once and restreams them on loopback; Frigate
records the main stream and detects on the sub stream. The stream URLs carry the camera's
credentials: `frigate-main` and `frigate-sub` in `secrets/hosts/bastion.yaml`, so rotating the
camera's password means updating both.

Detection runs OpenVINO on the iGPU with YOLOv9-s at 320×320, which the operator found more accurate on this camera than
the SSDLite model Frigate ships. Upstream publishes only PyTorch weights, so [yolov9-onnx.nix](../../../pkgs/yolov9-onnx.nix)
exports them at build time, and unpickling them runs their code, which Nix's sandbox contains. The `model` block sits at the top level because the camera reads
its input size there, not from the detector. False positives are held back by the zone's
`inertia` and the detect rate ([frigate.nix](../../../modules/services/frigate.nix)); the person filter keeps Frigate's
default scores until real ones from the debug view justify raising `min_score` and `threshold`, and the next knobs
after those are `min_area`, `min_ratio`/`max_ratio` and masks drawn in the UI.

Phylax on the phone cannot pass a sign-in page, so Authelia lets the phone's tailnet address in without one, as a viewer. Leave its Frigate Account empty:
it sends what is there with every request, and Authelia bans the phone for a wrong password. The phone needs Tailscale on, at home too; whoever signs in to Authelia there and is in `people` is admin with the password alone, since that rule asks for no second factor.

Frigate's Logs page reads a file s6 writes in upstream's container; the module has no s6, so `frigate-log` copies
Frigate's journal there in that format. go2rtc's and nginx's tabs stay empty (their logs are in the journal and
Loki).

Frigate probes every ten-second recording segment in its own process through OpenCV, whose ffmpeg logs the camera's
malformed SEI packets as errors, thousands a day; `OPENCV_FFMPEG_LOGLEVEL` keeps that decoder to fatal messages. The
ffmpeg processes Frigate spawns log through its own logger and are not affected.

Recordings, snapshots and the database live on `scratch/frigate` at `/var/lib/frigate`, rebuildable and not
snapshotted; Frigate refuses to start without that mount.
