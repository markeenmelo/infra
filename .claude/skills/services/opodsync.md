# oPodSync

[opodsync.nix](../../../modules/services/opodsync.nix) runs [oPodSync](https://github.com/kd2org/opodsync), a
gPodder-compatible sync server, at `podsync.DOMAIN` through the LAN proxy, on the LAN and the
tailnet only ([proxy skill](../proxy/SKILL.md)). It keeps the followed shows and the listening
history of the podcast apps signed in to it, and carries follows between AntennaPod and
[MinusPod](minuspod.md). The source is a tack pin served by PHP-FPM behind a Caddy site on loopback,
since nixpkgs neither packages nor configures it. Its settings are constants in a prepended PHP
file, because the release reads `BASE_URL` from no environment variable.

## How follows travel

- MinusPod to the phone: MinusPod's own gPodder sync pushes the feeds it serves, one way.
- The phone to MinusPod: `podcast-follows.service`, on a timer, reads oPodSync's database and adds
  each newly followed show through MinusPod's API
  ([podcast-follows.py](../../../assets/podcast-follows.py)). MinusPod's sync then pushes the
  ad-free feed and, with its replace switch on, withdraws the original.
- Unfollowing a MinusPod feed on the phone deletes that feed and its episodes from MinusPod. Only
  subscribed feeds are deleted, never YouTube or local ones. MinusPod withdrawing its own feeds
  looks the same in the database, so a removal seen while its sync does not push subscribed feeds
  is recorded and never acted on, and any other waits until the sync is on and idle.
- A feed MinusPod refuses is logged and not retried until it is followed again; any other failure,
  a host name it cannot resolve included, is retried for a day and fails the unit meanwhile.

The service runs as its own user, which reads oPodSync's database through its group, so the PHP app
the LAN reaches neither holds MinusPod's API token nor may connect to MinusPod.

`/srv/podcast-follows/follows.json` records the subscriptions already handled. Without it the
service does not run; an empty one makes the next run record everything present as handled, so shows
followed before then are left alone.

MinusPod has no listening history: it is not a player. The history is what the apps upload.

## Setup

1. In MinusPod, create an API token under Settings > Data and security > Security, and store it
   before the deploy. Changing MinusPod's password revokes it.

   ```sh
   read -rs t && printf %s "$t" | jaq -R . |
     sops set --value-stdin secrets/hosts/bastion.yaml '["minuspod"]["api-token"]'; unset t
   ```

2. After the deploy, open `https://podsync.DOMAIN/register.php` and create the account.
   Registration closes after the first one; until then anyone on the LAN or the tailnet can claim it.
   The password must hold no colon: oPodSync cuts it there.
3. In MinusPod, Settings > General > Integrations > gPodder sync: server
   `http://127.0.0.1:8284`, that account, Subscribed on, and Remove the original feed on. MinusPod
   may not reach bastion's LAN proxy, so the public name does not work there.
4. In AntennaPod, Settings > Synchronization > gpodder.net, with `https://podsync.DOMAIN` as the
   server and the same account. Let the first sync finish.
5. On bastion, `sudo -u podcast-follows touch /srv/podcast-follows/follows.json` starts the phone-to-MinusPod
   direction.

## Data

`/srv/opodsync`, owned by `opodsync`, holds the SQLite database and `/srv/podcast-follows` the bridge's
`follows.json`, both on the `/srv` backup root ([backups skill](../backups/SKILL.md)).
