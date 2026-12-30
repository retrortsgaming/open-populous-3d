// Zero-dependency WebSocket Signaling + Binary Relay Server for OpenPopulous3D
// Supports both WebRTC SDP/ICE signaling AND transparent binary room relay.
// Usage: node server/signaling/server.mjs [port]   (default port: 8765)

import http from "node:http";
import crypto from "node:crypto";

const PORT = Number(process.argv[2] || process.env.PORT || 8765);
const WS_GUID = "258EAFA5-E914-47DA-95CA-C5AB0DC85B11";

// rooms: Map<roomCode, { host: Client|null, guest: Client|null }>
const rooms = new Map();

function encodeFrame(opcode, payloadBuf) {
  const len = payloadBuf.length;
  let header;
  if (len < 126) {
    header = Buffer.alloc(2);
    header[0] = 0x80 | opcode;
    header[1] = len;
  } else if (len < 65536) {
    header = Buffer.alloc(4);
    header[0] = 0x80 | opcode;
    header[1] = 126;
    header.writeUInt16BE(len, 2);
  } else {
    header = Buffer.alloc(10);
    header[0] = 0x80 | opcode;
    header[1] = 127;
    header.writeBigUInt64BE(BigInt(len), 2);
  }
  return Buffer.concat([header, payloadBuf]);
}

class WsClient {
  constructor(socket) {
    this.socket = socket;
    this.buffer = Buffer.alloc(0);
    this.room = null;
    this.role = null;
    this.webrtc = false;
    this.closed = false;

    socket.on("data", (chunk) => this._onData(chunk));
    socket.on("close", () => this._cleanup());
    socket.on("error", () => this._cleanup());
  }

  sendText(obj) {
    if (this.closed) return;
    const payload = Buffer.from(JSON.stringify(obj), "utf8");
    this.socket.write(encodeFrame(0x1, payload));
  }

  sendBinary(buf) {
    if (this.closed) return;
    this.socket.write(encodeFrame(0x2, buf));
  }

  _onData(chunk) {
    this.buffer = Buffer.concat([this.buffer, chunk]);
    while (this.buffer.length >= 2) {
      const b0 = this.buffer[0];
      const b1 = this.buffer[1];
      const opcode = b0 & 0x0f;
      const masked = (b1 & 0x80) !== 0;
      let payloadLen = b1 & 0x7f;
      let offset = 2;

      if (payloadLen === 126) {
        if (this.buffer.length < 4) return;
        payloadLen = this.buffer.readUInt16BE(2);
        offset = 4;
      } else if (payloadLen === 127) {
        if (this.buffer.length < 10) return;
        payloadLen = Number(this.buffer.readBigUInt64BE(2));
        offset = 10;
      }

      const maskLen = masked ? 4 : 0;
      if (this.buffer.length < offset + maskLen + payloadLen) return;

      let maskKey = null;
      if (masked) {
        maskKey = this.buffer.subarray(offset, offset + 4);
        offset += 4;
      }

      const payload = Buffer.from(this.buffer.subarray(offset, offset + payloadLen));
      this.buffer = this.buffer.subarray(offset + payloadLen);

      if (masked && maskKey) {
        for (let i = 0; i < payload.length; i++) {
          payload[i] ^= maskKey[i & 3];
        }
      }

      if (opcode === 0x8) {
        this._cleanup();
        return;
      } else if (opcode === 0x9) {
        this.socket.write(encodeFrame(0xA, payload));
      } else if (opcode === 0x1) {
        this._onText(payload.toString("utf8"));
      } else if (opcode === 0x2) {
        this._onBinary(payload);
      }
    }
  }

  _peer() {
    if (!this.room) return null;
    const r = rooms.get(this.room);
    if (!r) return null;
    return this.role === "host" ? r.guest : r.host;
  }

  _onText(text) {
    let msg;
    try {
      msg = JSON.parse(text);
    } catch {
      return;
    }
    if (msg.type === "join") {
      const code = String(msg.room || "").trim().toUpperCase().slice(0, 12);
      const role = msg.role === "host" ? "host" : "guest";
      if (!code) {
        this.sendText({ type: "error", message: "Invalid room code." });
        return;
      }
      let r = rooms.get(code);
      if (role === "host") {
        if (r && r.host && !r.host.closed) {
          this.sendText({ type: "error", message: `Room ${code} already exists.` });
          return;
        }
        r = { host: this, guest: r ? r.guest : null };
        rooms.set(code, r);
      } else {
        if (!r || !r.host || r.host.closed) {
          this.sendText({ type: "error", message: `Room ${code} not found.` });
          return;
        }
        if (r.guest && !r.guest.closed) {
          this.sendText({ type: "error", message: `Room ${code} is full.` });
          return;
        }
        r.guest = this;
      }
      this.room = code;
      this.role = role;
      this.webrtc = Boolean(msg.webrtc);
      this.sendText({ type: "joined", room: code, role });
      if (r.host && r.guest) {
        const mode = (r.host.webrtc && r.guest.webrtc) ? "webrtc" : "relay";
        r.host.sendText({ type: "peer_joined", room: code, mode });
        r.guest.sendText({ type: "peer_joined", room: code, mode });
      }
    } else if (msg.type === "fallback_relay") {
      const other = this._peer();
      if (other) other.sendText({ type: "fallback_relay", room: this.room });
    } else if (msg.type === "signal") {
      const other = this._peer();
      if (other) other.sendText(msg);
    }
  }

  _onBinary(buf) {
    const other = this._peer();
    if (other) other.sendBinary(buf);
  }

  _cleanup() {
    if (this.closed) return;
    this.closed = true;
    try {
      this.socket.destroy();
    } catch {}
    if (this.room && rooms.has(this.room)) {
      const r = rooms.get(this.room);
      const other = this._peer();
      if (r.host === this) r.host = null;
      if (r.guest === this) r.guest = null;
      if (other && !other.closed) {
        other.sendText({ type: "peer_left", room: this.room });
      }
      if (!r.host && !r.guest) {
        rooms.delete(this.room);
      }
    }
  }
}

const server = http.createServer((req, res) => {
  res.writeHead(200, { "Content-Type": "application/json" });
  res.end(JSON.stringify({ ok: true, service: "open-populous-3d-signaling", rooms: rooms.size }));
});

server.on("upgrade", (req, socket) => {
  const key = req.headers["sec-websocket-key"];
  if (!key) {
    socket.destroy();
    return;
  }
  const accept = crypto.createHash("sha1").update(key + WS_GUID).digest("base64");
  socket.write(
    "HTTP/1.1 101 Switching Protocols\r\n" +
    "Upgrade: websocket\r\n" +
    "Connection: Upgrade\r\n" +
    `Sec-WebSocket-Accept: ${accept}\r\n\r\n`
  );
  new WsClient(socket);
});

server.listen(PORT, "0.0.0.0", () => {
  console.log(`OpenPopulous3D Signaling/Relay listening on ws://0.0.0.0:${PORT}`);
});
