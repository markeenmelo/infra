# Hermes

[hermes.nix](../../../modules/hermes.nix) runs the guest `hermes` as `microvm@hermes` on bastion, built the
way [agents.md](agents.md) describes for `agents` (cloud-hypervisor, userborn, the secrets share), except that a
deploy that changes it restarts it, with upstream's `services.hermes-agent` module from the `hermes-agent` pin.
Its tap's /24 is shared only with bastion, and the `hermes` nftables table lets it reach the internet alone and
nothing reach it but bastion itself. It joins the tailnet as `tag:hermes`
([main.tf](../../../opentofu/tailscale/main.tf)), whose one grant is admin clients to its port 22, which its
firewall opens on the tailnet interface alone. Its key is `hermes/tailscale-auth-key` in
`secrets/hosts/bastion.yaml`, moved from the `enrollment_keys` output like the agents guest's and read only while
`state.img` holds no login. Its images sit beside the agents guest's on `apps/agents`, neither snapshotted nor
backed up, so its memory, sessions and sign-ins are lost with `state.img`.

## Web UI and the mobile app

The gateway's Webapp is `https://hermes.DOMAIN` through the LAN proxy ([proxy skill](../proxy/SKILL.md)), from
the LAN and the tailnet; the Hermes mobile app connects to that address as a self-hosted server, so the phone needs
Tailscale on away from home. Authelia's forward auth stays off: the app cannot pass a login wall in front of the
Webapp. Hermes's own sign-in is the gate instead, self-hosted OIDC against Authelia with the `hermes` client,
which admits `marcos` alone with two factors ([services: identity](../services/identity.md)), since everyone who
signs in acts as its one owner. A loopback guard on the tap keeps bastion's processes other than Caddy off the
port. The Webapp trusts bastion's tap address for forwarded headers and accepts only its public host name.

## Credentials

The ChatGPT session is the one credential the guest holds: `hermes auth add openai-codex` (device code), once, as
`hermes` over SSH on the tailnet (`ssh hermes@hermes`); it lands in `state.img`, and is revoked from the ChatGPT
account's sessions. Whatever the agent reads can steer it into using or leaking it.
