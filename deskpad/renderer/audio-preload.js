'use strict';

const { contextBridge, ipcRenderer } = require('electron');

contextBridge.exposeInMainWorld('deskpadAudio', {
  update(values) {
    ipcRenderer.send('deskpad:spectrum', values);
  }
});
