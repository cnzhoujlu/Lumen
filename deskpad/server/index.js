'use strict';

const http = require('http');
const os = require('os');
const crypto = require('crypto');
const { URL } = require('url');
const { DeskpadSocket, acceptKey } = require('./ws');
const commands = require('./commands');
const { monitor: inputMonitor } = require('./input');

const PROTOCOL = 1;
const BASE_PORT = 17890;

function lanAddress() {
  const nets = os.networkInterfaces();
  const candidates = [];
  for (const entries of Object.values(nets)) {
    for (const net of entries || []) {
      if (net.family === 'IPv4' && !net.internal) candidates.push(net.address);
    }
  }
  return candidates.find((ip) => ip.startsWith('192.168.')) ||
    candidates.find((ip) => ip.startsWith('10.')) ||
    candidates.find((ip) => /^172\.(1[6-9]|2\d|3[01])\./.test(ip)) ||
    candidates[0] || '127.0.0.1';
}

class DeskpadServer {
  constructor({ onState } = {}) {
    this.onState = onState || (() => {});
    this.host = lanAddress();
    this.port = BASE_PORT;
    this.token = '';
    this.sockets = new Set();
    this.server = null;
    this.regenerateToken();
  }

  regenerateToken() {
    this.token = crypto.randomBytes(16).toString('hex');
    return this.token;
  }

  get pairingURL() {
    return `lumen-deskpad://pair?host=${encodeURIComponent(this.host)}&port=${this.port}&token=${this.token}&v=${PROTOCOL}`;
  }

  get state() {
    return {
      name: 'Lumen Deskpad Connect',
      protocol: PROTOCOL,
      host: this.host,
      port: this.port,
      url: this.pairingURL,
      connections: this.sockets.size,
      platform: process.platform
    };
  }

  notify() {
    const state = this.state;
    this.onState(state);
    for (const socket of this.sockets) socket.send({ type: 'state', state });
  }

  async start() {
    this.server = http.createServer((req, res) => this.handleHTTP(req, res));
    this.server.on('upgrade', (req, socket) => this.handleUpgrade(req, socket));

    for (let offset = 0; offset < 10; offset += 1) {
      const port = BASE_PORT + offset;
      const ok = await new Promise((resolve) => {
        const onError = () => {
          this.server.removeListener('error', onError);
          resolve(false);
        };
        this.server.once('error', onError);
        this.server.listen(port, '0.0.0.0', () => {
          this.server.removeListener('error', onError);
          this.port = port;
          resolve(true);
        });
      });
      if (ok) {
        inputMonitor.start();
        this.notify();
        return this;
      }
    }
    throw new Error('没有可用的 Deskpad 端口');
  }

  handleHTTP(req, res) {
    const url = new URL(req.url || '/', `http://${req.headers.host || 'localhost'}`);
    res.setHeader('Content-Type', 'application/json; charset=utf-8');
    res.setHeader('Cache-Control', 'no-store');
    res.setHeader('Access-Control-Allow-Origin', '*');

    if (url.pathname === '/health') {
      res.writeHead(200);
      res.end(JSON.stringify({ ok: true, name: this.state.name, protocol: PROTOCOL, port: this.port }));
      return;
    }
    if (url.pathname === '/pairing') {
      res.writeHead(200);
      res.end(JSON.stringify({ ok: true, url: this.pairingURL }));
      return;
    }
    res.writeHead(404);
    res.end(JSON.stringify({ ok: false, error: 'not-found' }));
  }

  handleUpgrade(req, socket) {
    const url = new URL(req.url || '/', `http://${req.headers.host || 'localhost'}`);
    if (url.pathname !== '/ws') {
      socket.destroy();
      return;
    }
    if (url.searchParams.get('token') !== this.token) {
      socket.write('HTTP/1.1 401 Unauthorized\r\nConnection: close\r\n\r\n');
      socket.destroy();
      return;
    }
    const key = req.headers['sec-websocket-key'];
    if (!key) {
      socket.destroy();
      return;
    }
    socket.write(
      'HTTP/1.1 101 Switching Protocols\r\n' +
      'Upgrade: websocket\r\n' +
      'Connection: Upgrade\r\n' +
      `Sec-WebSocket-Accept: ${acceptKey(key)}\r\n\r\n`
    );

    const ws = new DeskpadSocket(
      socket,
      (message) => this.handleMessage(ws, message),
      () => {
        this.sockets.delete(ws);
        this.notify();
      }
    );
    this.sockets.add(ws);
    ws.send({
      type: 'hello',
      server: {
        name: this.state.name,
        host: this.host,
        port: this.port,
        protocol: PROTOCOL,
        platform: process.platform,
        computerName: os.hostname(),
        computerModel: (os.cpus()[0] && os.cpus()[0].model) || 'Windows PC',
        bootTime: Date.now() - Math.round(os.uptime() * 1000),
        currentTime: Date.now(),
        capabilities: ['volume', 'media', 'clipboard', 'launch', 'shortcut', 'system', 'window', 'text']
      }
    });
    this.notify();
  }

  async handleMessage(ws, message) {
    if (!message || typeof message !== 'object') return;
    if (message.type === 'ping') {
      ws.send({ type: 'pong', t: message.t, now: Date.now() });
      return;
    }
    if (message.type !== 'command') return;
    const id = message.id || '';
    try {
      const data = await commands.execute(message.command, message.payload || {});
      ws.send({ type: 'result', id, ok: true, data });
    } catch (error) {
      ws.send({
        type: 'result',
        id,
        ok: false,
        error: String(error && error.message ? error.message : error)
      });
    }
  }

  broadcast(object) {
    for (const socket of this.sockets) socket.send(object);
  }

  disconnectAll() {
    for (const socket of this.sockets) socket.close();
    this.sockets.clear();
    this.notify();
  }

  stop() {
    this.disconnectAll();
    inputMonitor.stop();
    if (this.server) this.server.close();
  }
}

module.exports = { DeskpadServer, lanAddress };
