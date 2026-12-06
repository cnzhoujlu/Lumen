'use strict';

const path = require('path');
const { app, BrowserWindow, ipcMain, shell } = require('electron');
const { DeskpadServer } = require('./server');
const audioCapture = require('./audioCapture');

if (process.platform !== 'win32') {
  console.error('Lumen Deskpad Connect currently targets Windows only.');
  app.quit();
}

let mainWindow = null;
let server = null;

function createWindow() {
  mainWindow = new BrowserWindow({
    width: 1180,
    height: 780,
    minWidth: 920,
    minHeight: 620,
    title: 'Lumen Deskpad Connect',
    backgroundColor: '#0c0d12',
    autoHideMenuBar: true,
    webPreferences: {
      preload: path.join(__dirname, 'preload.js'),
      contextIsolation: true,
      nodeIntegration: false,
      sandbox: false
    }
  });
  mainWindow.loadFile(path.join(__dirname, 'renderer', 'index.html'));
  mainWindow.webContents.setWindowOpenHandler(({ url }) => {
    shell.openExternal(url);
    return { action: 'deny' };
  });
  mainWindow.on('closed', () => {
    mainWindow = null;
  });
}

function sendState(state) {
  if (mainWindow && !mainWindow.isDestroyed()) {
    mainWindow.webContents.send('deskpad:state', state);
  }
}

app.whenReady().then(async () => {
  app.setAppUserModelId('com.cnzhou.lumen.deskpad');
  server = new DeskpadServer({ onState: sendState });
  try {
    await server.start();
  } catch (error) {
    console.error(error);
  }
  createWindow();
  audioCapture.start();

  app.on('activate', () => {
    if (BrowserWindow.getAllWindows().length === 0) createWindow();
  });
});

ipcMain.handle('deskpad:state', () => server?.state ?? null);
ipcMain.handle('deskpad:regenerate', () => {
  server?.regenerateToken();
  server?.notify();
  return server?.state ?? null;
});
ipcMain.handle('deskpad:disconnect', () => {
  server?.disconnectAll();
  return server?.state ?? null;
});

app.on('window-all-closed', () => {
  audioCapture.stop();
  server?.stop();
  if (process.platform !== 'darwin') app.quit();
});
