// The small part of RFC 6455 a local relay needs: text messages, ping, close. No packages.
import { createHash } from "node:crypto";

const MAGIC = "258EAFA5-E914-47DA-95CA-C5AB0DC85B11";

/** Answers an HTTP upgrade. on.text(string), on.closed() (once). Returns {send, close, cut} or null. */
export function accept(req, socket, head, on, limit = 64 * 1024) {
  const key = req.headers["sec-websocket-key"];
  if (!key || req.headers["sec-websocket-version"] !== "13") { socket.end("HTTP/1.1 400 Bad Request\r\n\r\n"); return null; }
  const answer = createHash("sha1").update(key + MAGIC).digest("base64");
  socket.write("HTTP/1.1 101 Switching Protocols\r\nUpgrade: websocket\r\nConnection: Upgrade\r\nSec-WebSocket-Accept: " + answer + "\r\n\r\n");
  socket.setNoDelay(true);
  let rest = Buffer.from(head ?? []), parts = [], held = 0, over = false, said = false;
  const frame = (op, data) => {
    const n = data.length;
    const h = n < 126 ? Buffer.from([0x80 | op, n]) : n < 65536 ? Buffer.from([0x80 | op, 126, n >> 8, n & 255]) : Buffer.alloc(10);
    if (n >= 65536) { h[0] = 0x80 | op; h[1] = 127; h.writeBigUInt64BE(BigInt(n), 2); }
    if (!socket.destroyed && socket.writable) socket.write(Buffer.concat([h, data]));
  };
  const finish = () => { if (!over) { over = true; on.closed(); } };
  const close = (code, why = "") => {
    if (said) return;
    said = true;
    const b = Buffer.alloc(2 + Buffer.byteLength(why)); b.writeUInt16BE(code, 0); b.write(why, 2);
    frame(8, b); socket.end();
    setTimeout(() => socket.destroy(), 1000).unref();
  };
  const read = () => {
    while (rest.length >= 2 && !said) {
      const fin = rest[0] & 0x80, op = rest[0] & 15, masked = rest[1] & 0x80;
      let n = rest[1] & 127, at = 2;
      if (!masked || rest[0] & 0x70) return close(1002, "frame");
      if (n === 126) { if (rest.length < 4) return; n = rest.readUInt16BE(2); at = 4; }
      else if (n === 127) { if (rest.length < 10) return; const big = rest.readBigUInt64BE(2); if (big > BigInt(limit)) return close(4413, "big"); n = Number(big); at = 10; }
      if (n + held > limit) return close(4413, "big");
      if (rest.length < at + 4 + n) return;
      const mask = rest.subarray(at, at + 4), data = Buffer.from(rest.subarray(at + 4, at + 4 + n));
      for (let i = 0; i < n; i++) data[i] ^= mask[i & 3];
      rest = rest.subarray(at + 4 + n);
      if (op === 8) { close(1000); return finish(); }
      if (op === 9) { frame(10, data); continue; }
      if (op === 10) continue;
      if (op === 2 || (op === 0) !== (parts.length > 0)) return close(1003, "text only");
      parts.push(data); held += n;
      if (fin) { const all = Buffer.concat(parts).toString("utf8"); parts = []; held = 0; on.text(all); }
    }
  };
  socket.on("data", (d) => { rest = Buffer.concat([rest, d]); read(); });
  socket.on("close", finish);
  socket.on("error", () => socket.destroy());
  if (rest.length) queueMicrotask(read);
  return { send: (text) => { if (!said) frame(1, Buffer.from(text, "utf8")); }, close, cut: () => socket.destroy() };
}
