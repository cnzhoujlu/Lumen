'use strict';

const { contextBridge, ipcRenderer } = require('electron');

contextBridge.exposeInMainWorld('deskpad', {
  state: () => ipcRenderer.invoke('deskpad:state'),
  regenerate: () => ipcRenderer.invoke('deskpad:regenerate'),
  disconnect: () => ipcRenderer.invoke('deskpad:disconnect'),
  onState: (callback) => {
    const listener = (_event, state) => callback(state);
    ipcRenderer.on('deskpad:state', listener);
    return () => ipcRenderer.removeListener('deskpad:state', listener);
  }
});
