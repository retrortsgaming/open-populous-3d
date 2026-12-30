# OpenPopulous3D Signaling & Relay Server

Used by the **Online Room** multiplayer transport (`game/mp/mp_webrtc.gd`).

- If both clients have native WebRTC enabled, this server only exchanges SDP/ICE signaling packets and gameplay runs P2P.
- If native WebRTC is unavailable on desktop builds, this server transparently relays binary lockstep packets for the room code.

## Local / VPS Quick Start (Zero Dependencies)

Requires Node.js 18+:

```bash
node server/signaling/server.mjs 8765
```

Then in OpenPopulous3D → **Multiplayer** → **Online Room**, set the server URL to:
- Localhost testing: `ws://127.0.0.1:8765`
- LAN / VPS: `ws://<your-ip>:8765` (or `wss://<your-domain>` behind TLS proxy)

## Cloudflare Workers Deployment

`cloudflare_worker.js` provides a Durable Object implementation (`RoomObject`, binding `ROOMS`) for free/low-cost global hosting over `wss://`.
