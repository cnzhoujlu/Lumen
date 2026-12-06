'use strict';

const fs = require('fs');
const path = require('path');

const CANDIDATES = [
  'C:\\Program Files (x86)\\Steam',
  'C:\\Program Files\\Steam',
  path.join(process.env.LOCALAPPDATA || '', 'Steam')
];

function firstExisting(paths) {
  return paths.find((candidate) => candidate && fs.existsSync(candidate)) || '';
}

function libraryPaths(root) {
  const libraries = new Set([root]);
  const vdf = path.join(root, 'steamapps', 'libraryfolders.vdf');
  try {
    const text = fs.readFileSync(vdf, 'utf8');
    for (const match of text.matchAll(/"path"\s+"([^"]+)"/g)) {
      libraries.add(match[1].replace(/\\\\/g, '\\'));
    }
  } catch {}
  return Array.from(libraries);
}

function findExe(directory, depth = 0) {
  if (depth > 3) return '';
  let entries = [];
  try { entries = fs.readdirSync(directory, { withFileTypes: true }); } catch { return ''; }
  const candidates = entries
    .filter((entry) => entry.isFile() && /\.exe$/i.test(entry.name) && !/unins|setup|redist|crash|helper|launcher/i.test(entry.name))
    .map((entry) => path.join(directory, entry.name));
  if (candidates.length) {
    return candidates.sort((a, b) => {
      const score = (value) => (/launcher|start/i.test(path.basename(value)) ? 1 : 0);
      return score(a) - score(b);
    })[0];
  }
  for (const entry of entries) {
    if (!entry.isDirectory()) continue;
    const found = findExe(path.join(directory, entry.name), depth + 1);
    if (found) return found;
  }
  return '';
}

function parseAcf(file) {
  try {
    const text = fs.readFileSync(file, 'utf8');
    const value = (key) => {
      const match = text.match(new RegExp(`"${key}"\\s+"([^"]*)"`));
      return match ? match[1] : '';
    };
    const name = value('name');
    const appid = value('appid');
    const installDir = value('installdir');
    return { name, appid, installDir };
  } catch {
    return null;
  }
}

function scan() {
  const root = firstExisting(CANDIDATES);
  if (!root) return { root: '', games: [] };
  const games = [];
  for (const library of libraryPaths(root)) {
    const apps = path.join(library, 'steamapps');
    let entries = [];
    try { entries = fs.readdirSync(apps); } catch { continue; }
    for (const entry of entries.filter((name) => /\.acf$/i.test(name))) {
      const parsed = parseAcf(path.join(apps, entry));
      if (!parsed || !parsed.name) continue;
      const install = path.join(apps, 'common', parsed.installDir);
      const exe = findExe(install);
      if (!exe) continue;
      games.push({
        id: parsed.appid || entry,
        name: parsed.name,
        exe: path.basename(exe),
        path: exe,
        installDir: install
      });
    }
  }
  games.sort((a, b) => a.name.localeCompare(b.name));
  return { root, games };
}

module.exports = { scan };
