const path = require('path');
const { findElectron, findAsar, findMakensis } = require('./env');

const electron = findElectron();
const asar = findAsar();
const makensis = findMakensis();
const ok = process.platform === 'win32' && Boolean(electron) && Boolean(asar) && Boolean(makensis);
console.log('Lumen Deskpad Connect environment');
console.log('  platform:', process.platform);
console.log('  node:', process.version);
console.log('  electron:', electron || 'NOT FOUND');
console.log('  asar:', asar || 'NOT FOUND');
console.log('  makensis:', makensis || 'NOT FOUND');
console.log('  build folder:', path.resolve(__dirname, '..', 'build'));
if (!ok) {
  console.error('\nEnvironment check failed. Nothing was downloaded.');
  console.error('Provide a local Electron, @electron/asar and NSIS install, then retry.');
  process.exit(1);
}
console.log('\nEnvironment OK — no downloads will be performed.');
