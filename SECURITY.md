# Security policy

This repository is the whole configuration of a one-operator home fleet. Only `main` is
supported; there are no releases.

## Reporting

Report a vulnerability privately through GitHub's **Report a vulnerability** button on the
Security tab, never in a public issue, pull request or comment. Say what is affected, how to
reproduce it and what it exposes.

## In scope

- What the public edge and the LAN proxy serve: each app's hostname, port and denied paths,
  declared in its module's `fleet.web.apps` ([caddy.nix](modules/caddy.nix)), the sites built
  from them ([edge.nix](modules/edge.nix), [lan-proxy.nix](modules/lan-proxy.nix)), and the
  CrowdSec bans in front of the edge ([crowdsec.nix](modules/crowdsec.nix)).
- Sign-in: the Authelia portal, its access control and the OIDC clients apps declare in
  `fleet.oidc.clients` ([authelia.nix](modules/authelia.nix)), and each app's use of it.
- Remote access: SSH, the deploy account and its sudo rules ([deploy.nix](modules/deploy.nix)),
  Tailscale and the tailnet policy ([opentofu/tailscale](opentofu/tailscale)), and the host
  firewalls.
- Secret handling: anything that would put a plaintext secret, password hash or private key in
  Git, the Nix store or logs, or widen who can decrypt a file under `secrets/`
  ([.sops.yaml](.sops.yaml)).
- The CI workflows under [.forgejo/workflows](.forgejo/workflows), which run on bastion's host,
  and those under [.github/workflows](.github/workflows) until the GitHub cutover deletes them.

## Out of scope

- Findings that need the operator's own keys or devices.
- Values under `secrets/`, which are SOPS ciphertext by design.
- Denial of service against the home connection, and upstream bugs in nixpkgs or the apps,
  which go to their own projects.
