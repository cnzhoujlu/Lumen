'use strict';

const path = require('path');
const { BrowserWindow, ipcMain } = require('electron');

let captureWindow = null;
let latest = [];

function start() {
  if (captureWindow) return;
  captureWindow = new BrowserWindow({
    width: 1,
    height: 1,
    show: false,
    webPreferences: {
      preload: path.join(__dirname, 'renderer', 'audio-preload.js'),
      contextIsolation: true,
      nodeIntegration: false,
      sandbox: false,
      backgroundThrottling: false
    }
  });
  captureWindow.loadFile(path.join(__dirname, 'renderer', 'audio-capture.html'));
  captureWindow.webContents.on('console-message', (_event, _level, message) => {
    if (message) console.log('[audio-capture]', message);
  });
  captureWindow.on('closed', () => {
    captureWindow = null;
    latest = [];
  });
}

ipcMain.on('deskpad:spectrum', (_event, values) => {
  if (Array.isArray(values)) latest = values.slice(0, 64).map((value) => Math.max(0, Math.min(255, Number(value) || 0)));
});

function spectrum() {
  return latest;
}

function stop() {
  if (captureWindow && !captureWindow.isDestroyed()) captureWindow.destroy();
  captureWindow = null;
  latest = [];
}

module.exports = { start, stop, spectrum };
