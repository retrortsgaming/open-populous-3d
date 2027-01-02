// The online relay as a Cloudflare Worker: one Durable Object is one room. All rules are in room_core.js.
// Live. Its address is in ../game/net/online.gd. Putting a new version online needs the owner's own yes and cuts the
// lines of running matches for a moment.
import { GAME, PV, Room, cleanCode, newCode } from "./room_core.js";

const random = (n) => crypto.getRandomValues(new Uint8Array(n));

export default {
  async fetch(request, env) {
    const path = new URL(request.url).pathname;
    if (path === "/health") return new Response(`ok ${GAME} pv=${PV}`);
    if (request.headers.get("Upgrade") !== "websocket") return new Response("no", { status: 404 });
    if (path === "/v1/host") {
      for (let i = 0; i < 5; i++) {
        const answer = await this.room(env, newCode(random), request, true);
        if (answer.status !== 409) return answer;                 // 409: this code is in use
      }
      return new Response("busy", { status: 503 });
    }
    const code = path.startsWith("/v1/room/") ? cleanCode(path.slice(9)) : "";
    return code ? this.room(env, code, request, false) : new Response("no", { status: 404 });
  },
  room(env, code, request, fresh) {
    const headers = new Headers(request.headers);
    headers.set("x-room", code); headers.set("x-fresh", fresh ? "1" : "0");
    return env.ROOMS.get(env.ROOMS.idFromName(code)).fetch(new Request(request.url, { headers }));
  },
};

export class RoomObject {
  constructor(ctx) {
    this.ctx = ctx; this.room = null;
    ctx.blockConcurrencyWhile(async () => {
      const saved = await ctx.storage.get("room");
      if (!saved) return;
      const links = ctx.getWebSockets().map((conn) => ({ conn, seat: conn.deserializeAttachment()?.seat ?? -1, last: conn.deserializeAttachment()?.last ?? -1 }));
      this.room = Room.wake(saved, links, { random, now: Date.now() });
      this.saved = JSON.stringify(saved);
    });
  }

  async fetch(request) {
    const code = request.headers.get("x-room"), fresh = request.headers.get("x-fresh") === "1";
    if (fresh && this.room) return new Response("taken", { status: 409 });
    if (!this.room) this.room = new Room({ code: fresh ? code : "", random, now: Date.now() });   // "" lets nobody in
    const [client, server] = Object.values(new WebSocketPair());
    this.ctx.acceptWebSocket(server);
    server.serializeAttachment({ seat: -1, last: -1 });
    await this.carry(this.room.open(server, Date.now()));
    return new Response(null, { status: 101, webSocket: client });
  }

  async webSocketMessage(conn, text) { if (this.room) await this.carry(this.room.text(conn, text, Date.now())); }
  async webSocketClose(conn) { if (this.room) await this.carry(this.room.closed(conn, Date.now())); }
  async webSocketError(conn) { if (this.room) await this.carry(this.room.closed(conn, Date.now())); }
  async alarm() { this.alarmAt = 0; if (this.room) await this.carry(this.room.tick(Date.now())); }

  async carry(answers) {
    const r = this.room;
    for (const [conn, text, code, why] of answers) {
      try { if (text === null) { conn.serializeAttachment({ seat: -1, last: -1 }); setTimeout(() => { try { conn.close(code, why); } catch { /* gone already */ } }, 200); } else conn.send(text); } catch { /* its close event follows */ }
    }
    for (const [conn, l] of r.links) {                            // small notes that survive a sleep, written only when they change
      const last = l.seat >= 0 ? r.seats[l.seat].last : -1, a = conn.deserializeAttachment();
      if (a?.seat !== l.seat || a?.last !== last) conn.serializeAttachment({ seat: l.seat, last });
    }
    if (r.dead || (!r.links.size && !r.seats.some((p) => p))) {
      this.room = null; this.saved = ""; this.alarmAt = 0;
      await this.ctx.storage.deleteAll(); await this.ctx.storage.deleteAlarm();
      return;
    }
    const keep = r.snapshot();
    // Turns and the time of the last word change all the time and are not worth a write.
    const text = JSON.stringify({ ...keep, touched: 0, seats: keep.seats.map((p) => p && { ...p, last: p.gone ? p.last : -1 }) });
    if (r.seats[0] && text !== this.saved) {
      try { await this.ctx.storage.put("room", keep); this.saved = text; } catch { /* tried again with the next message */ }
    }
    // An alarm that comes early does no harm, so it is only moved when it would come too late.
    const due = r.deadline();
    if (due !== null && (!this.alarmAt || this.alarmAt <= Date.now() || due < this.alarmAt)) { await this.ctx.storage.setAlarm(due); this.alarmAt = due; }
  }
}
