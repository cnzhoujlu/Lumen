'use strict';

const crypto = require('crypto');

/**
 * A deliberately small RFC 6455 server implementation for Deskpad.
 * Deskpad only needs short JSON messages over loopback/LAN, so it avoids a
 * runtime dependency on `ws` and keeps the packaged app self-contained.
 */
class DeskpadSocket {
  constructor(socket, onMessage, onClose) {
    this.socket = socket;
    this.onMessage = onMessage;
    this.onClose = onClose;
    this.buffer = Buffer.alloc(0);
    this.open = true;
    socket.on('data', (chunk) => this.consume(chunk));
    socket.on('close', () => this.close());
    socket.on('error', () => this.close());
  }

  consume(chunk) {
    this.buffer = Buffer.concat([this.buffer, chunk]);
    while (this.buffer.length >= 2) {
      const first = this.buffer[0];
      const second = this.buffer[1];
      const opcode = first & 0x0f;
      const masked = (second & 0x80) !== 0;
      let length = second & 0x7f;
      let offset = 2;
      if (length === 126) {
        if (this.buffer.length < 4) return;
        length = this.buffer.readUInt16BE(2);
        offset = 4;
      } else if (length === 127) {
        if (this.buffer.length < 10) return;
        const big = this.buffer.readBigUInt64BE(2);
        if (big > BigInt(Number.MAX_SAFE_INTEGER)) return this.close();
        length = Number(big);
        offset = 10;
      }
      const maskOffset = offset;
      if (masked) offset += 4;
      if (this.buffer.length < offset + length) return;
      const mask = masked ? this.buffer.subarray(maskOffset, maskOffset + 4) : null;
      const payload = Buffer.from(this.buffer.subarray(offset, offset + length));
      this.buffer = this.buffer.subarray(offset + length);
      if (mask) {
        for (let i = 0; i < payload.length; i += 1) payload[i] ^= mask[i % 4];
      }
      if (opcode === 0x8) return this.close();
      if (opcode === 0x9) {
        this.sendFrame(payload, 0xA);
        continue;
      }
      if (opcode === 0xA) continue;
      if (opcode === 0x1 || opcode === 0x0) {
        try {
          this.onMessage(JSON.parse(payload.toString('utf8')));
        } catch {
          this.send({ type: 'error', message: 'invalid-json' });
        }
      }
    }
  }

  frame(payload, opcode = 0x1) {
    const length = payload.length;
    let header;
    if (length < 126) {
      header = Buffer.from([0x80 | opcode, length]);
    } else if (length < 65536) {
      header = Buffer.alloc(4);
      header[0] = 0x80 | opcode;
      header[1] = 126;
      header.writeUInt16BE(length, 2);
    } else {
      header = Buffer.alloc(10);
      header[0] = 0x80 | opcode;
      header[1] = 127;
      header.writeBigUInt64BE(BigInt(length), 2);
    }
    return Buffer.concat([header, payload]);
  }

  sendFrame(payload, opcode = 0x1) {
    if (!this.open || this.socket.destroyed) return;
    try {
      this.socket.write(this.frame(payload, opcode));
    } catch {
      this.close();
    }
  }

  send(object) {
    this.sendFrame(Buffer.from(JSON.stringify(object), 'utf8'));
  }

  close() {
    if (!this.open) return;
    this.open = false;
    try {
      this.socket.write(this.frame(Buffer.alloc(0), 0x8));
      this.socket.end();
    } catch {}
    this.onClose && this.onClose(this);
  }
}

function acceptKey(key) {
  return crypto
    .createHash('sha1')
    .update(key + '258EAFA5-E914-47DA-95CA-C5AB0DC85B11')
    .digest('base64');
}

module.exports = { DeskpadSocket, acceptKey };
