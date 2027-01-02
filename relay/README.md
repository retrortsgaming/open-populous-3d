# Relay for matches of up to four players

Own code, MIT like the game. The relay hands out seats, passes messages on and notices lost lines. It knows nothing about the game: every player's game runs the same world and only the orders travel.

| File | What it is |
|---|---|
| `room_core.js` | All rules of a room. No sockets, no timers |
| `worker.js`, `wrangler.toml` | Online relay for Cloudflare, run by the project. Its address is in `../game/net/online.gd`. A copy of the game with a relay of its own changes that line; an empty address leaves only the local network |
| `local_relay.mjs`, `ws_server.mjs` | Relay on your own PC for tests, with switches for delay, jitter, stall and drop (see the top of the file) |
| `../game/net/room_rules.gd`, `lan_relay.gd` | The same rules inside the host's game, for LAN |

The rules exist twice. Change a rule in both files.

## Messages (JSON text over WebSocket, `t` is the kind)

`/v1/host` opens a room, `/v1/room/CODE` leads to one. The first message is `enter` with `pv`, `game`, `as` (`host`, `join`, `back`), `me` (number of the running game) and for `back` the `seat` and the private `key`. The key never stands in an address.

| Kind | From | What |
|---|---|---|
| `room` | relay | your seat, key, code, state of all seats, `who` sits there |
| `peer` | relay | a seat is `on`, `drop` (held 30 s), `back` or `left`. `left` names the last turn everybody gets; the computer plays from the next one |
| `ping` `pong` `bye` | both | sign of life, time there and back, reason of a closed line |
| `hello` `ready` | guest, only to the host | name and version; agreed to table number `rev` |
| `table` `refuse` `start` `lobby` | host only | the table; no to a guest, also to one who sits at the table already; frozen start; back to the room |
| `loaded` `turn` `differ` | everybody | world built, with its check; orders of turn `n`; the worlds differ |
| `done` | everybody, only to the relay | the result is known; from now on nobody has to send turns |

Every message passed on carries `s`, the seat, written by the relay. `hello` and `ready` also carry `w`, the number of the person: every new person gets the next number, a returning one keeps it. So a host who was away sees when a seat has changed hands.

A match that stands still for 60 s: only the seats with the oldest last turn go, because everybody waits for them. The clock starts anew whenever the match gets on or a seat becomes free.

LAN ports: search UDP 8930 to 8933, rooms TCP 8934 to 8949, word `OP3D1`.
