// The relay on your own PC, for tests. Same room rules as the online one (room_core.js), and it can behave like a bad line.
//   node local_relay.mjs [port=9010] [bind=127.0.0.1] [delay=ms] [jitter=ms] [seed=n] [say=file]
// delay and jitter count one way, player to relay to player. Order is always kept, as on a real connection.
// Switches while it runs, only from this PC, with GET (seat 0 is the host):
//   /test/set?delay=80&jitter=40        /test/stall?code=ABC346&seat=1&ms=3000   nothing passes for a while
//   /test/drop?code=..&seat=1           cut the line, the player may return
//   /test/drop?code=..&seat=1&ms=60000  and refuse that player for so long
//   /test/rooms                         what is going on
import http from "node:http";
import { randomBytes } from "node:crypto";
import { writeFileSync } from "node:fs";
import { pathToFileURL } from "node:url";
import { GAME, PV, Room, cleanCode, newCode } from "./room_core.js";
import { accept } from "./ws_server.mjs";

export function serve({ port = 9010, bind = "127.0.0.1", delay = 0, jitter = 0, seed = 1 } = {}) {
  const rooms = new Map(), bans = [];
  const line = { delay, jitter };
  let dice = seed >>> 0;
  const roll = () => { dice = (Math.imul(dice, 1664525) + 1013904223) >>> 0; return dice / 4294967296; };
  const clock = () => Math.round(performance.now());

  /** One direction of one connection: a queue that never lets a later message pass an earlier one. */
  class Lane {
    constructor(run) { this.run = run; this.free = 0; this.stop = 0; this.queue = []; this.timer = null; }
    push(item) {
      const wait = line.delay / 2 + roll() * line.jitter / 2;
      this.free = Math.max(this.free, clock() + wait, this.stop);
      this.queue.push([this.free, item]); this.next();
    }
    stall(ms) { this.stop = clock() + ms; for (const q of this.queue) q[0] = Math.max(q[0], this.stop); }
    next() {
      if (this.timer || !this.queue.length) return;
      this.timer = setTimeout(() => {
        this.timer = null;
        while (this.queue.length && this.queue[0][0] <= clock()) this.run(this.queue.shift()[1]);
        this.next();
      }, Math.max(0, this.queue[0][0] - clock()));
    }
  }

  const carry = (room, answers) => {
    for (const [conn, text, code, why] of answers) conn.down.push(text === null ? { code, why } : { text });
    if (room.dead) rooms.delete(room.code);
  };

  const server = http.createServer((req, res) => {
    const url = new URL(req.url, "http://local");
    const say = (code, body) => { res.writeHead(code, { "content-type": "text/plain" }); res.end(body); };
    if (url.pathname === "/health") return say(200, `ok ${GAME} pv=${PV}`);
    if (!url.pathname.startsWith("/test/") || !/^(::1|(::ffff:)?127\.)/.test(req.socket.remoteAddress ?? "")) return say(404, "no");
    const n = (k) => Number(url.searchParams.get(k) ?? 0), room = rooms.get(url.searchParams.get("code") ?? "");
    const what = url.pathname.slice(6);
    if (what === "set") { line.delay = n("delay"); line.jitter = n("jitter"); return say(200, "ok"); }
    if (what === "rooms") return say(200, JSON.stringify([...rooms.values()].map((r) => ({ code: r.code, phase: r.phase, seats: r._states(), last: r.seats.map((p) => (p ? p.last : null)) }))));
    const p = room?.seats[n("seat")];
    if (!p || p.conn === null) return say(409, "nobody there");
    if (what === "stall") { p.conn.up.stall(n("ms")); p.conn.down.stall(n("ms")); return say(200, "ok"); }
    if (what === "drop") { if (n("ms")) bans.push({ key: p.key, until: clock() + n("ms") }); p.conn.ws.cut(); return say(200, "ok"); }
    say(404, "no");
  });

  server.on("upgrade", (req, socket, head) => {
    const path = new URL(req.url, "http://local").pathname;
    let room;
    if (path === "/v1/host" && rooms.size < 200) {
      let code; do code = newCode(randomBytes); while (rooms.has(code));
      room = new Room({ code, random: randomBytes, now: clock() }); rooms.set(code, room);
    } else if (path.startsWith("/v1/room/")) room = rooms.get(cleanCode(path.slice(9))) ?? new Room({ code: "", random: randomBytes, now: clock() });
    else { socket.end("HTTP/1.1 404 Not Found\r\n\r\n"); return; }
    const conn = { id: roll() };
    conn.up = new Lane((text) => {
      if (text === null) return carry(room, room.closed(conn, clock()));
      const ban = bans.find((b) => b.until > clock() && text.includes(b.key));
      if (ban) return conn.ws.cut();
      carry(room, room.text(conn, text, clock()));
    });
    conn.down = new Lane((a) => ("text" in a ? conn.ws.send(a.text) : setTimeout(() => conn.ws.close(a.code, a.why), 200)));
    conn.ws = accept(req, socket, head, { text: (s) => conn.up.push(s), closed: () => conn.up.push(null) });
    if (conn.ws) carry(room, room.open(conn, clock()));
  });

  const beat = setInterval(() => {
    for (const r of [...rooms.values()]) {
      carry(r, r.tick(clock()));
      if (!r.links.size && !r.seats.some((p) => p)) rooms.delete(r.code);     // the host never came in
    }
  }, 250);
  return new Promise((done, fail) => {
    server.once("error", fail);
    server.listen(port, bind, () => done({ port: server.address().port, rooms, line, close: () => { clearInterval(beat); server.closeAllConnections(); server.close(); } }));
  });
}

if (process.argv[1] && import.meta.url === pathToFileURL(process.argv[1]).href) {
  const o = Object.fromEntries(process.argv.slice(2).map((a) => a.split("=")));
  const num = (k, d) => (k in o ? Number(o[k]) : d);
  const r = await serve({ port: num("port", 9010), bind: o.bind ?? "127.0.0.1", delay: num("delay", 0), jitter: num("jitter", 0), seed: num("seed", 1) });
  console.log(`relay ws://${o.bind ?? "127.0.0.1"}:${r.port}`);
  if (o.say) writeFileSync(o.say, String(r.port));
}
