'use strict';

const { spawn } = require('child_process');
const fs = require('fs');
const os = require('os');
const path = require('path');

const DATA_DIR = path.join(process.env.APPDATA || os.tmpdir(), 'Lumen Deskpad');
const DATA_FILE = path.join(DATA_DIR, 'input-stats.json');

// Global, low-overhead Windows input probe. GetAsyncKeyState is polled in a
// long-lived PowerShell process so Electron does not need a native addon.
const PROBE_SCRIPT = String.raw`
Add-Type -TypeDefinition @"
using System;
using System.Runtime.InteropServices;
public static class DeskpadInputProbe {
  [DllImport("user32.dll")] public static extern short GetAsyncKeyState(int vKey);
}
"@
$previous = @{}
$totals = @{}
$buttons = @{ '1' = 0; '2' = 0; '4' = 0 }
for ($i = 1; $i -le 254; $i++) { $previous[$i] = $false; $totals[$i] = 0 }
while ($true) {
  for ($i = 1; $i -le 254; $i++) {
    $down = (([DeskpadInputProbe]::GetAsyncKeyState($i)) -band 0x8000) -ne 0
    if ($down -and -not $previous[$i]) { $totals[$i] = [int]$totals[$i] + 1 }
    $previous[$i] = $down
  }
  $keys = @{}
  foreach ($key in $totals.Keys) { if ($totals[$key] -gt 0) { $keys[[string]$key] = $totals[$key] } }
  @{ keys = $keys; buttons = @{ left = $totals[1]; right = $totals[2]; middle = $totals[4] } } | ConvertTo-Json -Compress
  Start-Sleep -Milliseconds 500
}
`;

const KEY_NAMES = {
  1: '鼠标左键', 2: '鼠标右键', 4: '鼠标中键', 8: 'Backspace', 9: 'Tab', 13: 'Enter',
  16: 'Shift', 17: 'Ctrl', 18: 'Alt', 19: 'Pause', 20: 'Caps Lock', 27: 'Esc', 32: 'Space',
  33: 'Page Up', 34: 'Page Down', 35: 'End', 36: 'Home', 37: '←', 38: '↑', 39: '→', 40: '↓',
  45: 'Insert', 46: 'Delete', 91: 'Win', 92: 'Win', 93: 'Menu',
  112: 'F1', 113: 'F2', 114: 'F3', 115: 'F4', 116: 'F5', 117: 'F6', 118: 'F7', 119: 'F8',
  120: 'F9', 121: 'F10', 122: 'F11', 123: 'F12', 186: ';', 187: '=', 188: ',', 189: '-',
  190: '.', 191: '/', 192: '`', 219: '[', 220: '\\\\', 221: ']', 222: "'"
};

function keyName(code) {
  const number = Number(code);
  if (KEY_NAMES[number]) return KEY_NAMES[number];
  if (number >= 48 && number <= 57) return String.fromCharCode(number);
  if (number >= 65 && number <= 90) return String.fromCharCode(number);
  if (number >= 96 && number <= 105) return `Num ${number - 96}`;
  return `VK ${number}`;
}

class InputMonitor {
  constructor() {
    this.child = null;
    this.totals = { keys: 0, clicks: 0, perKey: {}, buttons: { left: 0, right: 0, middle: 0 } };
    this.daily = {};
    this.lastRaw = { keys: 0, clicks: 0 };
    this.startedAt = new Date();
    this.load();
  }

  load() {
    try {
      const saved = JSON.parse(fs.readFileSync(DATA_FILE, 'utf8'));
      if (saved && typeof saved === 'object') {
        this.daily = saved.daily || {};
        this.totals = { ...this.totals, ...(saved.totals || {}) };
        this.totals.perKey = saved.totals?.perKey || {};
      }
    } catch {}
  }

  persist() {
    try {
      fs.mkdirSync(DATA_DIR, { recursive: true });
      fs.writeFileSync(DATA_FILE, JSON.stringify({ daily: this.daily, totals: this.totals }));
    } catch {}
  }

  start() {
    if (this.child) return;
    this.child = spawn('powershell.exe', ['-NoProfile', '-NonInteractive', '-ExecutionPolicy', 'Bypass', '-Command', PROBE_SCRIPT], {
      windowsHide: true,
      stdio: ['ignore', 'pipe', 'pipe']
    });
    let buffer = '';
    this.child.stdout.on('data', (chunk) => {
      buffer += chunk.toString('utf8');
      const lines = buffer.split(/\r?\n/);
      buffer = lines.pop() || '';
      for (const line of lines) {
        if (!line.trim()) continue;
        try {
          this.ingest(JSON.parse(line));
        } catch {}
      }
    });
    this.child.on('exit', () => {
      this.child = null;
    });
  }

  ingest(sample) {
    const keys = sample.keys || {};
    const buttons = sample.buttons || {};
    const keyTotal = Object.values(keys).reduce((sum, value) => sum + Number(value || 0), 0);
    const clickTotal = Number(buttons.left || 0) + Number(buttons.right || 0) + Number(buttons.middle || 0);
    const deltaKeys = Math.max(0, keyTotal - this.lastRaw.keys);
    const deltaClicks = Math.max(0, clickTotal - this.lastRaw.clicks);
    this.lastRaw = { keys: keyTotal, clicks: clickTotal };
    this.totals.keys += deltaKeys;
    this.totals.clicks += deltaClicks;
    this.totals.buttons.left += Number(buttons.left || 0) - (this.totals.buttons.left || 0);
    this.totals.buttons.right += Number(buttons.right || 0) - (this.totals.buttons.right || 0);
    this.totals.buttons.middle += Number(buttons.middle || 0) - (this.totals.buttons.middle || 0);
    this.totals.perKey = {};
    for (const [code, value] of Object.entries(keys)) {
      this.totals.perKey[keyName(code)] = Number(value);
    }
    const day = new Date().toISOString().slice(0, 10);
    if (!this.daily[day]) this.daily[day] = { keys: 0, clicks: 0 };
    this.daily[day].keys += deltaKeys;
    this.daily[day].clicks += deltaClicks;
    this.totals.daily = this.daily;
    this.persist();
  }

  get stats() {
    return {
      ...this.totals,
      daily: this.daily,
      startedAt: this.startedAt.toISOString(),
      running: Boolean(this.child)
    };
  }

  stop() {
    if (this.child) {
      this.child.kill();
      this.child = null;
    }
  }
}

const monitor = new InputMonitor();

module.exports = { InputMonitor, keyName, monitor };
