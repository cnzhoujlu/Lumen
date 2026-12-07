'use strict';

const { execFile } = require('child_process');
const fs = require('fs');
const os = require('os');
const path = require('path');
const { clipboard, shell, desktopCapturer } = require('electron');
const audio = require('./audio');
const mediaInfo = require('./media');
const { monitor: inputMonitor } = require('./input');
const games = require('./games');
const steam = require('./steam');
const audioCapture = require('../audioCapture');

const state = {
  volume: 50,
  muted: false,
  playing: false
};

function runPowerShell(script) {
  return new Promise((resolve, reject) => {
    execFile(
      'powershell.exe',
      ['-NoProfile', '-NonInteractive', '-ExecutionPolicy', 'Bypass', '-Command', '[Console]::OutputEncoding = New-Object System.Text.UTF8Encoding($false); $OutputEncoding = [Console]::OutputEncoding; ' + script],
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
  public static void Chord(int[] modifiers, byte key) {
    foreach (int modifier in modifiers) keybd_event((byte)modifier, 0, 0, UIntPtr.Zero);
    keybd_event(key, 0, 0, UIntPtr.Zero);
    keybd_event(key, 0, 2, UIntPtr.Zero);
    for (int i = modifiers.Length - 1; i >= 0; i--) keybd_event((byte)modifiers[i], 0, 2, UIntPtr.Zero);
  }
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

const VK = {
  ctrl: 0x11,
  control: 0x11,
  alt: 0x12,
  shift: 0x10,
  win: 0x5B,
  enter: 0x0D,
  return: 0x0D,
  escape: 0x1B,
  esc: 0x1B,
  tab: 0x09,
  space: 0x20,
  backspace: 0x08,
  delete: 0x2E,
  up: 0x26,
  down: 0x28,
  left: 0x25,
  right: 0x27,
  home: 0x24,
  end: 0x23,
  pageup: 0x21,
  pagedown: 0x22
};

function keyCode(token) {
  const value = String(token || '').toLowerCase();
  if (VK[value]) return VK[value];
  if (/^[a-z]$/.test(value)) return value.toUpperCase().charCodeAt(0);
  if (/^[0-9]$/.test(value)) return value.charCodeAt(0);
  if (/^f([1-9]|1[0-2])$/.test(value)) return 0x70 + Number(value.slice(1)) - 1;
  return null;
}

async function shortcut(spec) {
  const parts = String(spec || '').split('+').map((part) => part.trim().toLowerCase()).filter(Boolean);
  const key = keyCode(parts.pop());
  if (key == null) throw new Error('unknown-key');
  const modifiers = parts.map((part) => VK[part]).filter((value) => typeof value === 'number');
  await runPowerShell(`${KEY_SCRIPT}; [DeskpadKeys]::Chord(@(${modifiers.join(',')}), ${key})`);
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
      const sources = await desktopCapturer.getSources({
        types: ['screen'],
        thumbnailSize: { width: 1920, height: 1080 }
      });
      if (!sources.length) throw new Error('no-screen');
      const file = path.join(os.tmpdir(), `lumen-deskpad-${Date.now()}.png`);
      fs.writeFileSync(file, sources[0].thumbnail.toPNG());
      return { path: file };
    }
    case 'showDesktop':
      await runPowerShell(`${KEY_SCRIPT}; [DeskpadKeys]::Chord(@(0x5B), 0x44)`);
      return {};
    case 'shutdown':
      await runPowerShell('shutdown.exe /s /t 0');
      return {};
    case 'restart':
      await runPowerShell('shutdown.exe /r /t 0');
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
    await runPowerShell(`${KEY_SCRIPT}; [DeskpadKeys]::Chord(@(0x5B), 0x4D)`);
    return {};
  }
  if (action === 'focused') {
    const output = await runPowerShell(`
Add-Type -TypeDefinition @"
using System;
using System.Runtime.InteropServices;
using System.Text;
public static class DeskpadWindow {
  [DllImport("user32.dll")] public static extern IntPtr GetForegroundWindow();
  [DllImport("user32.dll", CharSet=CharSet.Unicode)] public static extern int GetWindowText(IntPtr hWnd, StringBuilder text, int count);
  public static string Title() { var b = new StringBuilder(512); GetWindowText(GetForegroundWindow(), b, 512); return b.ToString(); }
}
"@
[DeskpadWindow]::Title()
`);
    return { title: output };
  }
  throw new Error('unknown-window-action');
}

async function typeText(text) {
  const escaped = String(text || '').replace(/'/g, "''").replace(/[{}]/g, (ch) => `{${ch}}`);
  if (!escaped) return {};
  await runPowerShell(`$ws = New-Object -ComObject WScript.Shell; $ws.SendKeys('${escaped}')`);
  return {};
}

async function focusedTitle() {
  const result = await windowCommand('focused');
  return result.title || '';
}

function sensitiveApp(title) {
  return /1password|bitwarden|keepass|lastpass|密码|password|银行|bank|支付|payment|wallet|密钥|keychain/i.test(title);
}

async function clipboardRead() {
  const foreground = await focusedTitle();
  if (sensitiveApp(foreground)) {
    return {
      text: '',
      sensitive: true,
      reason: `当前前台窗口被识别为敏感应用：${foreground}`
    };
  }
  return { text: clipboard.readText(), sensitive: false };
}

async function audioSessions() {
  return await audio.sessions();
}

async function execute(command, payload = {}) {
  switch (command) {
    case 'ping':
      return { pong: Date.now() };
    case 'clipboard.read':
      return await clipboardRead();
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
    case 'media.info': {
      const info = await mediaInfo.info();
      state.playing = Boolean(info.playing);
      return info;
    }
    case 'audio.sessions':
      return await audioSessions();
    case 'audio.setApp':
      return await audio.setApp(payload.id, payload.volume);
    case 'audio.setDevice':
      return { id: payload.id };
    case 'audio.spectrum':
      return { values: audioCapture.spectrum() };
    case 'audio.group':
      return { id: payload.id, volume: payload.volume };
    case 'window.focused':
      return await windowCommand('focused');
    case 'input.stats':
      return inputMonitor.stats;
    case 'games.status':
      return await games.status(payload.exe);
    case 'games.steam':
      return steam.scan();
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
