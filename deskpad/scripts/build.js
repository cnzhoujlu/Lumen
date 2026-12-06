const fs = require('fs');
const path = require('path');
const { spawnSync } = require('child_process');
const { ROOT, findElectron, findAsar, findMakensis } = require('./env');

(async () => {

const buildDir = path.join(ROOT, 'build');
const unpacked = path.join(buildDir, 'win-unpacked');
const stage = path.join(buildDir, 'stage');
const appAsar = path.join(buildDir, 'app.asar');
const nsi = path.join(buildDir, 'installer.nsi');
const installer = path.join(buildDir, 'Lumen-Deskpad-Connect-1.0.0-setup.exe');

fs.rmSync(unpacked, { recursive: true, force: true });
fs.rmSync(stage, { recursive: true, force: true });
fs.rmSync(appAsar, { force: true });
fs.rmSync(installer, { force: true });
fs.rmSync(path.join(buildDir, 'lumen-deskpad-connect-1.0.0-x64.nsis.7z'), { force: true });
fs.rmSync(path.join(buildDir, 'electron-builder.json'), { force: true });
fs.mkdirSync(buildDir, { recursive: true });
fs.mkdirSync(stage, { recursive: true });

const electron = findElectron();
const asar = findAsar();
const makensis = findMakensis();
if (!electron || !asar || !makensis) {
  console.error('Build stopped: local Electron, @electron/asar or makensis is missing.');
  console.error('No environment or package was downloaded.');
  console.error('Electron:', electron || 'not found');
  console.error('asar:', asar || 'not found');
  console.error('makensis:', makensis || 'not found');
  process.exit(1);
}

// Copy the locally installed Electron runtime. Nothing is downloaded.
fs.cpSync(path.dirname(electron), unpacked, { recursive: true });
fs.rmSync(path.join(unpacked, 'resources', 'default_app.asar'), { force: true });
const exe = path.join(unpacked, 'Lumen Deskpad Connect.exe');
fs.renameSync(path.join(unpacked, 'electron.exe'), exe);

for (const item of ['main.js', 'preload.js', 'package.json', 'server', 'renderer', 'vendor']) {
  fs.cpSync(path.join(ROOT, item), path.join(stage, item), { recursive: true });
}
const asarApi = require(asar);
await asarApi.createPackageWithOptions(stage, appAsar, {});
if (!fs.existsSync(appAsar)) {
  console.error('asar package was not created.');
  process.exit(1);
}
fs.copyFileSync(appAsar, path.join(unpacked, 'resources', 'app.asar'));
fs.rmSync(stage, { recursive: true, force: true });

const nsiBody = `
!include "MUI2.nsh"
Unicode true
Name "Lumen Deskpad Connect"
OutFile "${installer.replace(/\\/g, '\\\\')}"
InstallDir "$LOCALAPPDATA\\Programs\\Lumen Deskpad Connect"
RequestExecutionLevel user
!define MUI_ICON "${path.join(ROOT, 'assets', 'app.ico').replace(/\\/g, '\\\\')}"
!insertmacro MUI_PAGE_WELCOME
!insertmacro MUI_PAGE_DIRECTORY
!insertmacro MUI_PAGE_INSTFILES
!insertmacro MUI_PAGE_FINISH
!insertmacro MUI_UNPAGE_CONFIRM
!insertmacro MUI_UNPAGE_INSTFILES
!insertmacro MUI_LANGUAGE "SimpChinese"
Section "Install"
  SetOutPath "$INSTDIR"
  File /r "${unpacked.replace(/\\/g, '\\\\')}\\*.*"
  CreateDirectory "$SMPROGRAMS\\Lumen Deskpad Connect"
  CreateShortcut "$SMPROGRAMS\\Lumen Deskpad Connect\\Lumen Deskpad Connect.lnk" "$INSTDIR\\Lumen Deskpad Connect.exe"
  CreateShortcut "$DESKTOP\\Lumen Deskpad Connect.lnk" "$INSTDIR\\Lumen Deskpad Connect.exe"
  WriteUninstaller "$INSTDIR\\Uninstall.exe"
  WriteRegStr HKCU "Software\\Microsoft\\Windows\\CurrentVersion\\Uninstall\\LumenDeskpadConnect" "DisplayName" "Lumen Deskpad Connect"
  WriteRegStr HKCU "Software\\Microsoft\\Windows\\CurrentVersion\\Uninstall\\LumenDeskpadConnect" "UninstallString" "$INSTDIR\\Uninstall.exe"
SectionEnd
Section "Uninstall"
  Delete "$DESKTOP\\Lumen Deskpad Connect.lnk"
  Delete "$SMPROGRAMS\\Lumen Deskpad Connect\\Lumen Deskpad Connect.lnk"
  RMDir "$SMPROGRAMS\\Lumen Deskpad Connect"
  RMDir /r "$INSTDIR"
  DeleteRegKey HKCU "Software\\Microsoft\\Windows\\CurrentVersion\\Uninstall\\LumenDeskpadConnect"
SectionEnd
`;
fs.writeFileSync(nsi, nsiBody, 'utf8');
const result = spawnSync(makensis, ['/V2', nsi], { cwd: ROOT, stdio: 'inherit', windowsHide: true });
if (result.status !== 0) {
  console.error('NSIS build failed.');
  process.exit(result.status ?? 1);
}

fs.rmSync(unpacked, { recursive: true, force: true });
fs.rmSync(appAsar, { force: true });
fs.rmSync(nsi, { force: true });
fs.writeFileSync(
  path.join(buildDir, 'README.md'),
  '# Build output\n\nLumen Deskpad Connect installer:\n\n`Lumen-Deskpad-Connect-1.0.0-setup.exe`\n\nThe build used the locally installed Electron runtime and local NSIS toolchain. No environment was downloaded.\n',
  'utf8'
);
console.log('Installer ready:', installer);
})().catch((error) => { console.error(error); process.exit(1); });
