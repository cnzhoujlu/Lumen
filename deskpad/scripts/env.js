const fs = require('fs');
const path = require('path');
const { execFileSync } = require('child_process');

const ROOT = path.resolve(__dirname, '..');
const CANDIDATES = [
  process.env.DESKPAD_ELECTRON_PATH,
  process.env.ELECTRON_PATH,
  path.join(ROOT, 'node_modules', 'electron', 'dist', 'electron.exe'),
  'C:\\Users\\zhouc\\Desktop\\GAMEDIT\\node_modules\\electron\\dist\\electron.exe',
  'C:\\Users\\zhouc\\Desktop\\EpisodeTrail\\node_modules\\electron\\dist\\electron.exe',
  'C:\\Users\\zhouc\\Desktop\\HTML\\dashboard\\node_modules\\electron\\dist\\electron.exe',
  'C:\\Users\\zhouc\\Desktop\\HTML\\DrinkingLife\\node_modules\\electron\\dist\\electron.exe',
  'C:\\Users\\zhouc\\Desktop\\electron-path-test\\electron.exe'
];

function findElectron() {
  for (const candidate of CANDIDATES) {
    if (candidate && fs.existsSync(candidate)) return candidate;
  }
  try {
    const command = process.platform === 'win32' ? 'where.exe' : 'which';
    return execFileSync(command, ['electron'], { encoding: 'utf8' }).split(/\r?\n/)[0].trim();
  } catch {
    return null;
  }
}

function findBuilder() {
  const candidates = [
    path.join(ROOT, 'node_modules', '.bin', process.platform === 'win32' ? 'electron-builder.cmd' : 'electron-builder'),
    'C:\\Users\\zhouc\\Desktop\\GAMEDIT\\node_modules\\.bin\\electron-builder.cmd',
    'C:\\Users\\zhouc\\Desktop\\EpisodeTrail\\node_modules\\.bin\\electron-builder.cmd',
    'C:\\Users\\zhouc\\Desktop\\dialogue-game-studio\\node_modules\\.bin\\electron-builder.cmd'
  ];
  for (const candidate of candidates) if (fs.existsSync(candidate)) return candidate;
  return null;
}

function findAsar() {
  const candidates = [
    path.join(ROOT, 'node_modules', '@electron', 'asar', 'lib', 'asar.js'),
    'C:\\Users\\zhouc\\Desktop\\GAMEDIT\\node_modules\\@electron\\asar\\lib\\asar.js',
    'C:\\Users\\zhouc\\Desktop\\EpisodeTrail\\node_modules\\@electron\\asar\\lib\\asar.js',
    'C:\\Users\\zhouc\\Desktop\\dialogue-game-studio\\node_modules\\@electron\\asar\\lib\\asar.js'
  ];
  for (const candidate of candidates) if (fs.existsSync(candidate)) return candidate;
  return null;
}

function findMakensis() {
  const roots = [
    path.join(process.env.LOCALAPPDATA || '', 'electron-builder', 'Cache'),
    'C:\\Users\\zhouc\\AppData\\Local\\electron-builder\\Cache'
  ];
  for (const root of roots) {
    if (!fs.existsSync(root)) continue;
    const dirs = fs.readdirSync(root).filter((name) => name.startsWith('nsis-'));
    for (const dir of dirs) {
      const candidates = [
        path.join(root, dir, 'makensis.exe'),
        path.join(root, dir, 'Bin', 'makensis.exe')
      ];
      for (const candidate of candidates) if (fs.existsSync(candidate)) return candidate;
      const nested = fs.readdirSync(path.join(root, dir), { withFileTypes: true });
      for (const child of nested) {
        if (!child.isDirectory()) continue;
        const candidate = path.join(root, dir, child.name, 'Bin', 'makensis.exe');
        if (fs.existsSync(candidate)) return candidate;
      }
    }
  }
  try {
    return execFileSync('where.exe', ['makensis'], { encoding: 'utf8' }).split(/\r?\n/)[0].trim();
  } catch {
    return null;
  }
}

module.exports = { ROOT, findElectron, findBuilder, findAsar, findMakensis };
