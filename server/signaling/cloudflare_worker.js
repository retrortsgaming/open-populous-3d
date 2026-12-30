// Cloudflare Worker + Durable Object signaling & relay server for OpenPopulous3D.
// Deploy with: wrangler deploy (configure a Durable Object binding named ROOMS).

export default {
  async fetch(request, env) {
    const url = new URL(request.url);
    if (request.headers.get("Upgrade") !== "websocket") {
      return new Response(JSON.stringify({ ok: true, service: "open-populous-3d-signaling" }), {
        headers: { "Content-Type": "application/json" }
      });
    }
    const room = (url.searchParams.get("room") || "LOBBY").toUpperCase().slice(0, 12);
    const id = env.ROOMS.idFromName(room);
    return env.ROOMS.get(id).fetch(request);
  }
};

export class RoomObject {
  constructor(state) {
    this.state = state;
    this.peers = new Map(); // ws -> { role }
  }

  async fetch(request) {
    const pair = new WebSocketPair();
    const [client, server] = Object.values(pair);
    server.accept();
    this.peers.set(server, { role: null });

    server.addEventListener("message", (ev) => {
      if (typeof ev.data === "string") {
        let msg;
        try { msg = JSON.parse(ev.data); } catch { return; }
        if (msg.type === "join") {
          const role = msg.role === "host" ? "host" : "guest";
          this.peers.set(server, { role, webrtc: Boolean(msg.webrtc) });
          server.send(JSON.stringify({ type: "joined", room: msg.room, role }));
          if (this.peers.size >= 2) {
            const vals = Array.from(this.peers.values());
            const mode = vals.every((p) => p.webrtc) ? "webrtc" : "relay";
            for (const ws of this.peers.keys()) {
              ws.send(JSON.stringify({ type: "peer_joined", room: msg.room, mode }));
            }
          }
        } else if (msg.type === "fallback_relay" || msg.type === "signal") {
          for (const ws of this.peers.keys()) {
            if (ws !== server) ws.send(ev.data);
          }
        }
      } else {
        for (const ws of this.peers.keys()) {
          if (ws !== server) ws.send(ev.data);
        }
      }
    });

    const cleanup = () => {
      this.peers.delete(server);
      for (const ws of this.peers.keys()) {
        try { ws.send(JSON.stringify({ type: "peer_left" })); } catch {}
      }
    };
    server.addEventListener("close", cleanup);
    server.addEventListener("error", cleanup);
    return new Response(null, { status: 101, webSocket: client });
  }
}
