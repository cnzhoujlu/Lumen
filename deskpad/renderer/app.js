'use strict';

const qrNode = document.getElementById('qrcode');
const pairUrlNode = document.getElementById('pairUrl');
const statusPill = document.getElementById('statusPill');
const statusText = document.getElementById('statusText');
const hostNode = document.getElementById('host');
const portNode = document.getElementById('port');
const countNode = document.getElementById('count');
const devicesNode = document.getElementById('devices');
const refresh = document.getElementById('refresh');
const disconnect = document.getElementById('disconnect');

let latest = null;

function renderQR(url) {
  if (!url || typeof qrcode !== 'function') {
    qrNode.textContent = '—';
    return;
  }
  try {
    const qr = qrcode(0, 'M');
    qr.addData(url, 'Byte');
    qr.make();
    qrNode.innerHTML = qr.createSvgTag({ cellSize: 4, margin: 4 });
  } catch (error) {
    qrNode.textContent = 'QR';
    console.error(error);
  }
}

function render(state) {
  latest = state;
  if (!state) return;
  renderQR(state.url);
  pairUrlNode.textContent = state.url || '—';
  hostNode.textContent = state.host || '—';
  portNode.textContent = state.port || '—';
  countNode.textContent = String(state.connections || 0);
  const connected = (state.connections || 0) > 0;
  statusPill.classList.toggle('connected', connected);
  statusText.textContent = connected ? `${state.connections} 台设备已连接` : '等待手机连接';
  devicesNode.classList.toggle('empty', !connected);
  devicesNode.innerHTML = connected
    ? Array.from({ length: state.connections || 0 }, (_, index) =>
        `<div class="device-row"><span><i></i>Lumen iPhone / iPad ${index + 1}</span><span>已连接</span></div>`
      ).join('')
    : '<div class="empty-device">还没有设备连接</div>';
}

refresh.addEventListener('click', async () => {
  const state = await window.deskpad.regenerate();
  render(state);
});

disconnect.addEventListener('click', async () => {
  const state = await window.deskpad.disconnect();
  render(state);
});

window.deskpad.state().then(render);
window.deskpad.onState(render);
setInterval(async () => {
  if (!latest) return;
  try {
    const response = await fetch(`http://127.0.0.1:${latest.port}/health`, { cache: 'no-store' });
    if (!response.ok) throw new Error('offline');
  } catch {
    statusText.textContent = '本地服务未响应';
  }
}, 5000);
