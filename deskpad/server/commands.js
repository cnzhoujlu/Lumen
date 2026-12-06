'use strict';

const { execFile } = require('child_process');
const os = require('os');
const path = require('path');
const { clipboard, shell } = require('electron');

const state = {
  volume: 50,
  muted: false,
  playing: false
};

function runPowerShell(script) {
  return new Promise((resolve, reject) => {
    execFile(
      'powershell.exe',
      ['-NoProfile', '-NonInteractive', '-ExecutionPolicy', 'Bypass', '-Command', script],
      { windowsHide: true, timeout: 7000, maxBuffer: 1024 * 1024 },
      (error, stdout, stderr) => {
        if (error) return reject(new Error((stderr || error.message || '').trim()));
        resolve(String(stdout || '').trim());
      }
    );
  });
}

const KEY_SCRIPT = `
Add-Type -TypeDefinition @"
using System;
using System.Runtime.InteropServices;
public static class DeskpadKeys {
  [DllImport("user32.dll")] public static extern void keybd_event(byte vk, byte scan, uint flags, UIntPtr extra);
  public static void Tap(byte key) { keybd_event(key, 0, 0, UIntPtr.Zero); keybd_event(key, 0, 2, UIntPtr.Zero); }
}
"@
`;

async function mediaKey(code) {
  await runPowerShell(`${KEY_SCRIPT}; [DeskpadKeys]::Tap(${code})`);
}

async function volumeStep(direction) {
  const key = direction > 0 ? 0xAF : 0xAE;
  const count = Math.min(50, Math.max(1, Math.round(Math.abs(direction) / 2)));
  await runPowerShell(`${KEY_SCRIPT}; 1..${count} | ForEach-Object { [DeskpadKeys]::Tap(${key}) }`);
}

const NAMED_KEYS = {
  enter: '{ENTER}',
  escape: '{ESC}',
  esc: '{ESC}',
  tab: '{TAB}',
  space: ' ',
  backspace: '{BACKSPACE}',
  delete: '{DELETE}',
  up: '{UP}',
  down: '{DOWN}',
  left: '{LEFT}',
  right: '{RIGHT}',
  home: '{HOME}',
  end: '{END}',
  pageup: '{PGUP}',
  pagedown: '{PGDN}'
};

function sendKeysFromSpec(spec) {
  const parts = String(spec || '').split('+').map((part) => part.trim().toLowerCase()).filter(Boolean);
  const key = parts.pop();
  if (!key) throw new Error('empty-shortcut');
  let prefix = '';
  if (parts.includes('ctrl') || parts.includes('control')) prefix += '^';
  if (parts.includes('alt')) prefix += '%';
  if (parts.includes('shift')) prefix += '+';
  const keyToken = NAMED_KEYS[key] || key.slice(0, 1);
  return prefix + keyToken;
}

async function shortcut(spec) {
  const keys = sendKeysFromSpec(spec);
  const escaped = keys.replace(/'/g, "''");
  await runPowerShell(`$ws = New-Object -ComObject WScript.Shell; $ws.SendKeys('${escaped}')`);
}

async function media(action) {
  switch (action) {
    case 'playPause':
      await mediaKey(0xB3);
      state.playing = !state.playing;
      return { playing: state.playing };
    case 'next':
      await mediaKey(0xB0);
      return {};
    case 'previous':
      await mediaKey(0xB1);
      return {};
    case 'stop':
      await mediaKey(0xB2);
      state.playing = false;
      return { playing: false };
    case 'volumeUp':
      await volumeStep(6);
      return { volume: state.volume };
    case 'volumeDown':
      await volumeStep(-6);
      return { volume: state.volume };
    default:
      throw new Error('unknown-media-action');
  }
}

async function setVolume(value) {
  const target = Math.max(0, Math.min(100, Math.round(Number(value) || 0)));
  const delta = target - state.volume;
  if (Math.abs(delta) >= 2) await volumeStep(delta);
  state.volume = target;
  state.muted = false;
  return { volume: state.volume, muted: false };
}

async function toggleMute() {
  await mediaKey(0xAD);
  state.muted = !state.muted;
  return { muted: state.muted };
}

async function launch(payload) {
  const target = String(payload?.target || '').trim();
  if (!target) throw new Error('empty-target');
  if (/^https?:\/\//i.test(target) || /^mailto:/i.test(target)) {
    await shell.openExternal(target);
  } else if (/^[A-Za-z0-9_.-]+\.exe$/i.test(target)) {
    await new Promise((resolve, reject) => {
      execFile('cmd.exe', ['/c', 'start', '', target], { windowsHide: true }, (error) => {
        if (error) reject(error); else resolve();
      });
    });
  } else {
    const error = await shell.openPath(path.normalize(target));
    if (error) throw new Error(error);
  }
  return { target };
}

async function system(action) {
  switch (action) {
    case 'lock':
      await runPowerShell('rundll32.exe user32.dll,LockWorkStation');
      return {};
    case 'sleep':
      await runPowerShell('rundll32.exe powrprof.dll,SetSuspendState 0,1,0');
      return {};
    case 'screenshot': {
      const file = path.join(os.tmpdir(), `lumen-deskpad-${Date.now()}.png`);
      const safe = file.replace(/'/g, "''");
      await runPowerShell(`
Add-Type -AssemblyName System.Windows.Forms
Add-Type -AssemblyName System.Drawing
$bounds = [System.Windows.Forms.Screen]::PrimaryScreen.Bounds
$bmp = New-Object System.Drawing.Bitmap $bounds.Width, $bounds.Height
$graphics = [System.Drawing.Graphics]::FromImage($bmp)
$graphics.CopyFromScreen($bounds.Location, [System.Drawing.Point]::Empty, $bounds.Size)
$bmp.Save('${safe}', [System.Drawing.Imaging.ImageFormat]::Png)
$graphics.Dispose(); $bmp.Dispose()
Write-Output '${safe}'
`);
      return { path: file };
    }
    case 'showDesktop':
      await runPowerShell('$ws = New-Object -ComObject WScript.Shell; $ws.SendKeys(\'{LWIN}d\')');
      return {};
    default:
      throw new Error('unknown-system-action');
  }
}

async function windowCommand(action, payload) {
  if (action === 'list') {
    const output = await runPowerShell(
      'Get-Process | Where-Object { $_.MainWindowTitle -ne "" } | Select-Object -First 30 Id,ProcessName,MainWindowTitle | ConvertTo-Json -Compress'
    );
    const parsed = output ? JSON.parse(output) : [];
    return { windows: Array.isArray(parsed) ? parsed : [parsed] };
  }
  if (action === 'activate') {
    const title = String(payload?.title || '').replace(/'/g, "''");
    if (!title) throw new Error('empty-window');
    await runPowerShell(`$ws = New-Object -ComObject WScript.Shell; [void]$ws.AppActivate('${title}')`);
    return { title };
  }
  if (action === 'minimize') {
    await runPowerShell(`${KEY_SCRIPT}; [DeskpadKeys]::Tap(0x5B); [DeskpadKeys]::Tap(0x4D)`);
    return {};
  }
  throw new Error('unknown-window-action');
}

async function typeText(text) {
  const escaped = String(text || '').replace(/'/g, "''").replace(/[{}]/g, (ch) => `{${ch}}`);
  if (!escaped) return {};
  await runPowerShell(`$ws = New-Object -ComObject WScript.Shell; $ws.SendKeys('${escaped}')`);
  return {};
}

async function execute(command, payload = {}) {
  switch (command) {
    case 'ping':
      return { pong: Date.now() };
    case 'clipboard.read':
      return { text: clipboard.readText() };
    case 'clipboard.write':
      clipboard.writeText(String(payload.text || ''));
      return { ok: true };
    case 'volume.get':
      return { volume: state.volume, muted: state.muted };
    case 'volume.set':
      return await setVolume(payload.value);
    case 'volume.mute':
      return await toggleMute();
    case 'media':
      return await media(payload.action);
    case 'shortcut':
      await shortcut(payload.keys);
      return { keys: payload.keys };
    case 'launch':
      return await launch(payload);
    case 'system':
      return await system(payload.action);
    case 'window':
      return await windowCommand(payload.action, payload);
    case 'text.type':
      return await typeText(payload.text);
    default:
      throw new Error('unknown-command');
  }
}

module.exports = { execute, state };
