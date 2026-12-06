const { spawn } = require('child_process');
const path = require('path');
const { ROOT, findElectron } = require('./env');

const electron = findElectron();
if (!electron) {
  console.error('Electron was not found locally.');
  console.error('Set DESKPAD_ELECTRON_PATH to an existing electron.exe, or install dependencies manually.');
  process.exit(1);
}

const env = { ...process.env, DESKPAD_DEV: '1' };
// The host shell can set ELECTRON_RUN_AS_NODE for tooling. Deskpad needs the
// real Electron runtime, otherwise require('electron') is unavailable.
delete env.ELECTRON_RUN_AS_NODE;
const child = spawn(electron, [ROOT], {
  cwd: ROOT,
  stdio: 'inherit',
  env
});
child.on('exit', (code) => process.exit(code ?? 0));
child.on('error', (error) => {
  console.error('Unable to start Electron:', error.message);
  process.exit(1);
});
