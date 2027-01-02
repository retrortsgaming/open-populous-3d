// OpenPopulous3D multiplayer: the rules of one room. No sockets, no timers, no Node and no Cloudflare in here.
// The shell (worker.js or local_relay.mjs) calls enter points with the time in milliseconds and carries out the answers:
//   [conn, text]              send this text
//   [conn, null, code, why]   close this connection, a moment later: some players' programs drop messages that arrive
//                             together with the close
// game/net/room_rules.gd is the same set of rules for the relay inside the game. Change both together: the script in
// game/tests/relay_cases.json is played against both of them.

export const PV = 1;                 // relay protocol
export const GAME = "op3d-1";        // the only game this relay serves
export const LETTERS = "ACDEFGHJKMNPQRTUVWXY34679";   // no B/8, I/1/L, O/0, S/5, Z/2
export const CODE_LENGTH = 6;
export const SEATS = 4;
export const LIMIT = {
  message: 64 * 1024, turn: 16 * 1024, first: 1024,
  rate: 30, burst: 60, strikes: 5,
  enter: 5000,                       // a connection has to say who it is
  hold: 30000,                       // seat kept after a lost line
  quietLobby: 20000, quietLoading: 50000, quietPlaying: 12000,
  loading: 100000, stall: 60000,
  idle: 2 * 3600 * 1000,             // a room where nobody does anything: a lobby, a forgotten result page. Turns count as doing
  starts: 10, startEach: 3000,       // starts in reserve, and the time that gives one back: each start is written to storage
  ring: 16,                          // turns of every seat kept for a player who comes back
};
export const SHUT = { done: 1000, bad: 4400, refused: 4403, silent: 4408, replaced: 4409, over: 4410, big: 4413, fast: 4429 };

const HOST_ONLY = new Set(["table", "refuse", "start", "lobby"]);
const TO_HOST = new Set(["hello", "ready"]);
const IN_MATCH = new Set(["loaded", "turn", "differ", "done"]);
const HEX32 = /^[0-9a-f]{32}$/;
const isInt = (n, lo, hi) => Number.isInteger(n) && n >= lo && n <= hi;

export function cleanCode(text) {
  const code = String(text).toUpperCase().replace(/[\s-]/g, "");
  return code.length === CODE_LENGTH && [...code].every((c) => LETTERS.includes(c)) ? code : "";
}

/** random(n) gives n whole numbers from 0 to 255. Numbers that would favour the first letters are thrown away. */
export function newCode(random) {
  const top = 256 - (256 % LETTERS.length);
  let code = "";
  while (code.length < CODE_LENGTH) for (const b of random(CODE_LENGTH)) {
    if (b < top && code.length < CODE_LENGTH) code += LETTERS[b % LETTERS.length];
  }
  return code;
}

export class Room {
  /** hostCloses: the relay lives inside the host's game, so the room ends when the host leaves. */
  constructor({ code, random, now, hostCloses = false }) {
    this.code = code; this.random = random; this.hostCloses = hostCloses;
    this.phase = "lobby"; this.dead = false;
    this.seats = [null, null, null, null];
    this.links = new Map();          // conn -> {seat, since, tokens, at, bad}
    this.start = ""; this.id = ""; this.startAt = 0; this.touched = now;
    this.moved = now;                // when the match last got on
    this.count = 0;                  // people seated so far
    this.starts = LIMIT.starts; this.startsAt = now;
    this.out = [];
  }

  // ---- entry points: each returns the answers and empties the list

  open(conn, now) {
    this.links.set(conn, { seat: -1, since: now, tokens: LIMIT.burst, at: now, bad: 0 });
    return this._take();
  }

  text(conn, raw, now) {
    const l = this.links.get(conn);
    if (!l) return this._take();
    if (l.seat >= 0) this.seats[l.seat].heard = now;
    l.tokens = Math.min(LIMIT.burst, l.tokens + Math.max(0, now - l.at) * LIMIT.rate / 1000); l.at = now;
    if (l.tokens < 1) { this._shut(conn, SHUT.fast, "fast", now); return this._take(); }
    l.tokens -= 1;
    const size = typeof raw === "string" ? byteLength(raw) : Infinity;
    if (size > (l.seat < 0 ? LIMIT.first : LIMIT.message)) { this._shut(conn, SHUT.big, "big", now); return this._take(); }
    let m = null;
    try { m = JSON.parse(raw); } catch { /* counted below */ }
    if (!m || typeof m !== "object" || Array.isArray(m) || typeof m.t !== "string") this._bad(conn, l, now);
    else if (l.seat < 0) this._enter(conn, l, m, now);
    else this._message(conn, l, m, size, now);
    return this._take();
  }

  closed(conn, now) {
    const l = this.links.get(conn);
    if (l) { this.links.delete(conn); if (l.seat >= 0) this._drop(l.seat, now); }
    return this._take();
  }

  tick(now) {
    for (const [conn, l] of [...this.links]) if (l.seat < 0 && now - l.since >= LIMIT.enter) this._shut(conn, SHUT.silent, "silent", now);
    const quiet = this._quiet(), stuck = now - this.moved >= LIMIT.stall ? this._stuck() : [];
    for (let s = 0; s < SEATS && !this.dead; s++) {
      const p = this.seats[s];
      if (!p || p.gone) continue;
      if (p.conn !== null && now - p.heard >= quiet) this._shut(p.conn, SHUT.silent, "silent", now);
      if (p.conn === null && now >= p.held) this._free(s, "lost", now);
      else if (this.phase === "loading" && !p.loaded && now - this.startAt >= LIMIT.loading) this._free(s, "slow", now);
      else if (stuck.includes(s) && p.conn !== null) this._free(s, "stalled", now);
    }
    if (!this.dead && now - this.touched >= LIMIT.idle) this._end("idle", now);
    return this._take();
  }

  /** When tick has something to do next, or null. */
  deadline() {
    if (this.dead) return null;
    const t = [];
    for (const l of this.links.values()) if (l.seat < 0) t.push(l.since + LIMIT.enter);
    for (const p of this.seats) {
      if (!p || p.gone) continue;
      t.push(p.conn === null ? p.held : p.heard + this._quiet());
      if (this.phase === "loading" && !p.loaded) t.push(this.startAt + LIMIT.loading);
    }
    if (this._stuck().length) t.push(this.moved + LIMIT.stall);
    if (this.seats.some((p) => p)) t.push(this.touched + LIMIT.idle);
    return t.length ? Math.min(...t) : null;
  }

  /** For a shell that can be put to sleep. The turns kept for a player who comes back are not in it. */
  snapshot() {
    const seats = this.seats.map((p) => p && { key: p.key, me: p.me, who: p.who, done: p.done, held: p.held, gone: p.gone, loaded: p.loaded, last: p.last });
    return { code: this.code, phase: this.phase, start: this.start, id: this.id, startAt: this.startAt, touched: this.touched, count: this.count, seats };
  }

  /** links: [{conn, seat, last}] still open. Seats without one are held from now on. After a restart of the server there
      are none, and nobody knows the last turn any more: such a seat is "fresh" and its next turn says where it is. */
  static wake(saved, links, { random, now }) {
    const r = new Room({ code: saved.code, random, now });
    Object.assign(r, { phase: saved.phase, start: saved.start, id: saved.id, startAt: saved.startAt, touched: saved.phase === "lobby" ? saved.touched : now, count: saved.count });
    r.seats = saved.seats.map((p) => p && { ...p, conn: null, held: p.held || now + LIMIT.hold, heard: now, ring: [], fresh: saved.phase !== "lobby" && !p.gone });
    for (const { conn, seat, last } of links) {
      r.links.set(conn, { seat: r.seats[seat] ? seat : -1, since: now, tokens: LIMIT.burst, at: now, bad: 0 });
      if (r.seats[seat]) Object.assign(r.seats[seat], { conn, held: 0, last: Math.max(last ?? -1, r.seats[seat].last), fresh: (last ?? -1) < 0 && r.seats[seat].fresh });
    }
    return r;
  }

  // ---- inside

  _take() { const o = this.out; this.out = []; return o; }
  _quiet() { return this.phase === "lobby" ? LIMIT.quietLobby : this.phase === "loading" ? LIMIT.quietLoading : LIMIT.quietPlaying; }
  _newest() { return Math.max(-1, ...this.seats.map((p) => (p && !p.gone ? p.last : -1))); }
  /** The oldest last turn: everybody waits for the players who have it. Who knows the result owes no more turns. */
  _oldest() { return Math.min(...this.seats.map((p) => (p && !p.gone && !p.done ? p.last : Infinity))); }
  /** The seats that hold up the others. Being ahead by less than somebody else is no fault: everybody has an own lead. */
  _stuck() {
    const old = this._oldest();
    if (this.phase !== "playing" || old >= this._newest()) return [];
    return [0, 1, 2, 3].filter((s) => { const p = this.seats[s]; return p && !p.gone && !p.done && p.conn !== null && p.last === old; });
  }
  _send(conn, m) { this.out.push([conn, typeof m === "string" ? m : JSON.stringify(m)]); }
  _others(seat, m) { const text = typeof m === "string" ? m : JSON.stringify(m); this.seats.forEach((p, s) => { if (p && s !== seat && p.conn !== null) this._send(p.conn, text); }); }
  _states() { return this.seats.map((p) => (!p ? "free" : p.gone ? "left" : p.conn === null ? "held" : "on")); }

  _bad(conn, l, now) { l.bad += 1; if (l.bad >= LIMIT.strikes || l.seat < 0) this._shut(conn, SHUT.bad, "bad", now); }

  _shut(conn, code, why, now) {
    const l = this.links.get(conn);
    this.links.delete(conn);
    this.out.push([conn, null, code, why]);
    if (l && l.seat >= 0) this._drop(l.seat, now);
  }

  _refuse(conn, why) {
    this._send(conn, { t: "bye", why });
    this.links.delete(conn);
    this.out.push([conn, null, SHUT.refused, why]);
  }

  _enter(conn, l, m, now) {
    if (m.t !== "enter") return this._bad(conn, l, now);
    if (m.pv !== PV) return this._refuse(conn, "pv");
    if (m.game !== GAME) return this._refuse(conn, "game");
    if (typeof m.me !== "string" || m.me.length < 8 || m.me.length > 40) return this._refuse(conn, "bad");
    if (m.as === "host") {
      if (!this.code || this.dead || this.seats.some((p) => p)) return this._refuse(conn, "taken");
      return this._sit(conn, l, 0, m.me, now);
    }
    if (cleanCode(m.code) !== this.code || !this.seats[0] || this.dead) return this._refuse(conn, "code");
    if (m.as === "back") {
      const p = isInt(m.seat, 0, SEATS - 1) ? this.seats[m.seat] : null;
      if (!p || p.gone || p.key !== m.key) return this._refuse(conn, "gone");
      return this._return(conn, l, m.seat, now);
    }
    if (m.as !== "join") return this._refuse(conn, "bad");
    const mine = this.seats.findIndex((p) => p && !p.gone && p.me === m.me);   // the same running game after a change of network
    if (mine >= 0) return this._return(conn, l, mine, now);
    if (this.phase !== "lobby") return this._refuse(conn, "started");
    const free = this.seats.indexOf(null);
    if (free < 0) return this._refuse(conn, "full");
    this._sit(conn, l, free, m.me, now);
  }

  _sit(conn, l, seat, me, now) {
    const key = [...this.random(16)].map((b) => b.toString(16).padStart(2, "0")).join("");
    this.seats[seat] = { key, me, who: ++this.count, conn, held: 0, heard: now, gone: false, done: false, loaded: false, last: -1, ring: [] };
    l.seat = seat; this.touched = now;
    this._welcome(conn, seat, false);
    this._others(seat, { t: "peer", seat, is: "on" });
  }

  _return(conn, l, seat, now) {
    const p = this.seats[seat];
    if (p.conn !== null) {
      this.links.delete(p.conn);
      this.out.push([p.conn, null, SHUT.replaced, "replaced"]);
    }
    Object.assign(p, { conn, held: 0, heard: now });
    if (p.last <= this._oldest()) this.moved = now;
    l.seat = seat; this.touched = now;
    this._welcome(conn, seat, true);
    if (this.phase !== "lobby") {
      this._send(conn, this.start);
      this.seats.forEach((q, s) => { if (q && s !== seat && q.loaded) this._send(conn, q.loaded); });
      for (const [s, q] of this.seats.entries()) if (q && s !== seat) for (const text of q.ring) this._send(conn, text);
    }
    this._others(seat, { t: "peer", seat, is: "back" });
  }

  _welcome(conn, seat, back) {
    this._send(conn, { t: "room", pv: PV, code: this.code, seat, key: this.seats[seat].key, back, phase: this.phase,
      peers: this._states(), gone: this.seats.map((p) => (p && p.gone ? p.last : null)),
      who: this.seats.map((p) => (p && !p.gone ? p.who : null)) });
  }

  _drop(seat, now) {
    const p = this.seats[seat];
    p.conn = null; p.held = now + LIMIT.hold;
    this._others(seat, { t: "peer", seat, is: "drop" });
  }

  /** The seat is given up for good: an explicit leave, or the time of a held seat is over. */
  _free(seat, why, now) {
    const p = this.seats[seat];
    if (p.conn !== null) {
      this._send(p.conn, { t: "bye", why });
      this.links.delete(p.conn);
      this.out.push([p.conn, null, why === "leave" ? SHUT.done : SHUT.over, why]);
      p.conn = null;
    }
    this.touched = now; this.moved = now;
    if (this.phase === "lobby") {
      this.seats[seat] = null;
      if (seat === 0) return this._end("host", now);
    } else p.gone = true;
    // last: the newest turn of this seat that everybody gets. From the turn after it the computer plays.
    this._others(seat, { t: "peer", seat, is: "left", why, last: p.last });
    if (seat === 0 && this.hostCloses) return this._end("host", now);
    if (!this.seats.some((q) => q && !q.gone)) return this._end("empty", now);
    this._allLoaded(now);
  }

  _end(why) {
    this.dead = true;
    for (const conn of this.links.keys()) {
      this._send(conn, { t: "bye", why });
      this.out.push([conn, null, SHUT.over, why]);
    }
    this.links.clear();
    this.seats = [null, null, null, null];
  }

  _allLoaded(now) {
    if (this.phase !== "loading" || this.seats.some((p) => p && !p.gone && !p.loaded)) return;
    this.phase = "playing"; this.moved = now;
  }

  _message(conn, l, m, size, now) {
    const seat = l.seat, p = this.seats[seat], t = m.t;
    if (t === "ping") return this._send(conn, { t: "pong", c: Number.isFinite(m.c) ? m.c : 0 });
    if (t === "leave") return this._free(seat, "leave", now);
    if (HOST_ONLY.has(t) ? seat !== 0 : !TO_HOST.has(t) && !IN_MATCH.has(t)) return this._bad(conn, l, now);
    this.touched = now;
    m.s = seat;                      // the relay says who speaks, never the message
    if (TO_HOST.has(t)) {
      m.w = p.who;                   // the same seat can hold somebody else later
      if (seat !== 0 && this.phase === "lobby" && this.seats[0].conn !== null) this._send(this.seats[0].conn, m);
      return;
    }
    if (t === "refuse") {
      if (!isInt(m.to, 1, SEATS - 1)) return this._bad(conn, l, now);
      const q = this.seats[m.to];
      if (!q || this.phase !== "lobby") return;
      if (q.conn !== null) this._send(q.conn, m);
      return this._free(m.to, /^[a-z]{1,16}$/.test(m.why) ? m.why : "refused", now);
    }
    if (t === "table") { if (this.phase === "lobby") this._others(seat, m); return; }
    if (t === "start") return this._start(conn, l, m, now);
    if (t === "lobby") {
      if (this.phase === "lobby") return;
      this.phase = "lobby"; this.start = ""; this.id = "";
      this.seats = this.seats.map((q) => (q && q.gone ? null : q));
      return this._others(seat, m);
    }
    if (this.phase === "lobby" || m.id !== this.id) return;      // late words of a match that is over
    if (t === "done") { p.done = true; this.moved = now; return; }
    if (t === "differ") return this._others(seat, m);
    const text = JSON.stringify(m);
    if (t === "loaded") {
      if (p.loaded) return;
      p.loaded = text;
      this._others(seat, text);
      return this._allLoaded(now);
    }
    if (size > LIMIT.turn) return this._shut(conn, SHUT.big, "big", now);
    if (!Number.isInteger(m.n) || m.n < 0) return this._bad(conn, l, now);
    if (p.fresh && m.n > p.last) p.last = m.n - 1;
    p.fresh = false;
    if (m.n <= p.last) return;                                    // sent again after a return
    if (m.n !== p.last + 1) return this._shut(conn, SHUT.bad, "gap", now);
    const old = this._oldest(), level = old >= this._newest();
    p.last = m.n;
    if (level || this._oldest() > old) this.moved = now;
    p.ring.push(text); if (p.ring.length > LIMIT.ring) p.ring.shift();
    this._others(seat, text);
  }

  _start(conn, l, m, now) {
    const list = Array.isArray(m.seats) ? m.seats : [];
    const people = list.filter((s) => s !== -1);
    if (this.phase !== "lobby" || !HEX32.test(m.id) || list.length !== SEATS || !list.every((s) => isInt(s, -1, SEATS - 1))
      || list[0] !== 0 || new Set(people).size !== people.length) return this._bad(conn, l, now);
    this.starts = Math.min(LIMIT.starts, this.starts + (now - this.startsAt) / LIMIT.startEach); this.startsAt = now;
    if (this.starts < 1) return this._bad(conn, l, now);
    this.starts -= 1;
    this.seats.forEach((q, s) => {                                // somebody without a place at the table
      if (!q || people.includes(s)) return;
      if (q.conn !== null) { this._refuse(q.conn, "started"); q.conn = null; }
      this.seats[s] = null;
    });
    this.phase = "loading"; this.id = m.id; this.startAt = now; this.start = JSON.stringify(m);
    for (const q of this.seats) if (q) Object.assign(q, { loaded: false, done: false, last: -1, ring: [], fresh: false });
    this._others(0, this.start);
    for (const s of people) if (!this.seats[s]) {                 // left in the same moment
      this.seats[s] = { key: "", me: "", who: 0, conn: null, held: 0, heard: now, gone: true, done: false, loaded: false, last: -1, ring: [] };
      for (const q of this.seats) if (q && q.conn !== null) this._send(q.conn, { t: "peer", seat: s, is: "left", why: "leave", last: -1 });
    }
  }
}

function byteLength(s) {
  let n = s.length;
  for (let i = 0; i < s.length; i++) { const c = s.charCodeAt(i); if (c > 0x7ff) n += c >= 0xd800 && c < 0xe000 ? 1 : 2; else if (c > 0x7f) n += 1; }
  return n;
}
