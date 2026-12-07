'use strict';

const { execFile } = require('child_process');
const path = require('path');

function listProcesses() {
  return new Promise((resolve) => {
    execFile('powershell.exe', ['-NoProfile', '-NonInteractive', '-ExecutionPolicy', 'Bypass', '-Command',
      '[Console]::OutputEncoding = New-Object System.Text.UTF8Encoding($false); $OutputEncoding = [Console]::OutputEncoding; Get-Process | Where-Object { $_.MainWindowTitle -ne "" -or $_.ProcessName -ne "" } | Select-Object ProcessName,Id,MainWindowTitle | ConvertTo-Json -Compress'
    ], { windowsHide: true, timeout: 8000, maxBuffer: 2 * 1024 * 1024 }, (error, stdout) => {
      if (error) return resolve([]);
      try {
        const parsed = JSON.parse(String(stdout || '[]').trim() || '[]');
        resolve(Array.isArray(parsed) ? parsed : [parsed]);
      } catch {
        resolve([]);
      }
    });
  });
}

async function status(exe) {
  const target = path.basename(String(exe || '').trim()).toLowerCase().replace(/\.exe$/, '');
  const processes = await listProcesses();
  const match = processes.find((row) => {
    const name = String(row.ProcessName || '').toLowerCase();
    const title = String(row.MainWindowTitle || '').toLowerCase();
    return target && (name === target || name.includes(target) || title.includes(target));
  });
  return {
    running: Boolean(match),
    name: match ? match.ProcessName : '',
    title: match ? match.MainWindowTitle : '',
    processes: processes.slice(0, 80).map((row) => row.ProcessName).filter(Boolean)
  };
}

module.exports = { status };
