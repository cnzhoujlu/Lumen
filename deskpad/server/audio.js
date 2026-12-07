'use strict';

const { execFile } = require('child_process');

// Windows Core Audio session interop. This is intentionally self-contained so
// the packaged app does not need a native npm module.
const AUDIO_SCRIPT = String.raw`
[Console]::OutputEncoding = New-Object System.Text.UTF8Encoding($false)
$OutputEncoding = [Console]::OutputEncoding
Add-Type -TypeDefinition @"
using System;
using System.Diagnostics;
using System.Runtime.InteropServices;
using System.Text;

[ComImport, Guid("BCDE0395-E52F-467C-8E3D-C4579291692E")]
class MMDeviceEnumeratorComObject {}

[ComImport, Guid("A95664D2-9614-4F35-A746-DE8DB63617E6"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
interface IMMDeviceEnumerator {
    int EnumAudioEndpoints(int dataFlow, int stateMask, out IMMDeviceCollection devices);
    int GetDefaultAudioEndpoint(int dataFlow, int role, out IMMDevice endpoint);
    int GetDevice(string id, out IMMDevice device);
    int RegisterEndpointNotificationCallback(IntPtr client);
    int UnregisterEndpointNotificationCallback(IntPtr client);
}

[ComImport, Guid("0BD7A1BE-7A1A-44DB-8397-CC5392387B5E"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
interface IMMDeviceCollection { int GetCount(out int count); int Item(int index, out IMMDevice device); }

[ComImport, Guid("D666063F-1587-4E43-81F1-B948E807363F"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
interface IMMDevice {
    int Activate(ref Guid iid, int clsCtx, IntPtr activationParams, [MarshalAs(UnmanagedType.IUnknown)] out object interfacePointer);
    int OpenPropertyStore(int access, out IntPtr properties);
    int GetId([MarshalAs(UnmanagedType.LPWStr)] out string id);
    int GetState(out int state);
}

[ComImport, Guid("77AA99A0-1BD6-484F-8BC7-2C654C9A9B6F"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
interface IAudioSessionManager2 {
    int GetAudioSessionControl(ref Guid sessionGuid, int streamFlags, out IAudioSessionControl control);
    int GetSimpleAudioVolume(ref Guid sessionGuid, int streamFlags, out ISimpleAudioVolume volume);
    int GetSessionEnumerator(out IAudioSessionEnumerator enumerator);
    int RegisterSessionNotification(IntPtr notification);
    int UnregisterSessionNotification(IntPtr notification);
    int RegisterDuckNotification(string sessionId, IntPtr notification);
    int UnregisterDuckNotification(string sessionId);
}

[ComImport, Guid("E2F5BB11-0570-40CA-ACDD-3AA01277DEE8"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
interface IAudioSessionEnumerator { int GetCount(out int count); int GetSession(int index, out IAudioSessionControl session); }

[ComImport, Guid("F4B1A599-7266-4319-A8CA-E70ACB11E8CD"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
interface IAudioSessionControl {
    int GetState(out int state);
    int GetDisplayName([MarshalAs(UnmanagedType.LPWStr)] out string name);
    int SetDisplayName([MarshalAs(UnmanagedType.LPWStr)] string name, ref Guid eventContext);
    int GetIconPath([MarshalAs(UnmanagedType.LPWStr)] out string path);
    int SetIconPath([MarshalAs(UnmanagedType.LPWStr)] string path, ref Guid eventContext);
    int GetGroupingParam(out Guid grouping);
    int SetGroupingParam(ref Guid grouping, ref Guid eventContext);
    int RegisterAudioSessionNotification(IntPtr notification);
    int UnregisterAudioSessionNotification(IntPtr notification);
}

[ComImport, Guid("BFB7FF88-7239-4FC9-8FA2-07C950BE9C6D"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
interface IAudioSessionControl2 {
    int GetState(out int state);
    int GetDisplayName([MarshalAs(UnmanagedType.LPWStr)] out string name);
    int SetDisplayName([MarshalAs(UnmanagedType.LPWStr)] string name, ref Guid eventContext);
    int GetIconPath([MarshalAs(UnmanagedType.LPWStr)] out string path);
    int SetIconPath([MarshalAs(UnmanagedType.LPWStr)] string path, ref Guid eventContext);
    int GetGroupingParam(out Guid grouping);
    int SetGroupingParam(ref Guid grouping, ref Guid eventContext);
    int RegisterAudioSessionNotification(IntPtr notification);
    int UnregisterAudioSessionNotification(IntPtr notification);
    int GetSessionIdentifier([MarshalAs(UnmanagedType.LPWStr)] out string id);
    int GetSessionInstanceIdentifier([MarshalAs(UnmanagedType.LPWStr)] out string id);
    int GetProcessId(out uint pid);
    int IsSystemSoundsSession();
    int SetDuckingPreference(bool enabled);
}

[ComImport, Guid("87CE5498-68D6-44E5-9215-6DA47EF883D8"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
interface ISimpleAudioVolume {
    int SetMasterVolume(float level, ref Guid eventContext);
    int GetMasterVolume(out float level);
    int SetMute(bool mute, ref Guid eventContext);
    int GetMute(out bool mute);
}

public static class DeskpadAudio {
    static IAudioSessionEnumerator Enumerator() {
        var deviceEnumerator = (IMMDeviceEnumerator)new MMDeviceEnumeratorComObject();
        IMMDevice device;
        deviceEnumerator.GetDefaultAudioEndpoint(0, 1, out device);
        object obj;
        Guid iid = typeof(IAudioSessionManager2).GUID;
        device.Activate(ref iid, 23, IntPtr.Zero, out obj);
        IAudioSessionEnumerator sessions;
        ((IAudioSessionManager2)obj).GetSessionEnumerator(out sessions);
        return sessions;
    }

    public static string Sessions() {
        var result = new StringBuilder();
        var sessions = Enumerator();
        int count;
        sessions.GetCount(out count);
        for (int i = 0; i < count; i++) {
            IAudioSessionControl control;
            sessions.GetSession(i, out control);
            var control2 = control as IAudioSessionControl2;
            if (control2 == null) continue;
            uint pid;
            control2.GetProcessId(out pid);
            if (pid == 0) continue;
            float volume = 50;
            var simple = control as ISimpleAudioVolume;
            if (simple != null) simple.GetMasterVolume(out volume);
            string name;
            try { name = Process.GetProcessById((int)pid).ProcessName; } catch { name = "app"; }
            result.Append(pid).Append('|').Append(name.Replace("|", " ")).Append('|').Append((int)Math.Round(volume * 100)).Append('\n');
        }
        return result.ToString();
    }

    public static void SetApp(uint pid, float volume) {
        var sessions = Enumerator();
        int count;
        sessions.GetCount(out count);
        for (int i = 0; i < count; i++) {
            IAudioSessionControl control;
            sessions.GetSession(i, out control);
            var control2 = control as IAudioSessionControl2;
            if (control2 == null) continue;
            uint current;
            control2.GetProcessId(out current);
            if (current != pid) continue;
            var simple = control as ISimpleAudioVolume;
            if (simple == null) continue;
            Guid context = Guid.Empty;
            simple.SetMasterVolume(volume, ref context);
            return;
        }
    }
}
"@
`;

function run(script) {
  return new Promise((resolve, reject) => {
    execFile('powershell.exe', ['-NoProfile', '-NonInteractive', '-ExecutionPolicy', 'Bypass', '-Command', script], {
      windowsHide: true,
      timeout: 10000,
      maxBuffer: 2 * 1024 * 1024
    }, (error, stdout, stderr) => {
      if (error) return reject(new Error((stderr || error.message || '').trim()));
      resolve(String(stdout || '').trim());
    });
  });
}

async function sessions() {
  const output = await run(`${AUDIO_SCRIPT}; [DeskpadAudio]::Sessions()`);
  const rows = output.split(/\r?\n/).filter(Boolean).map((line) => {
    const [pid, name, volume] = line.split('|');
    return { id: pid, name: name || '应用', volume: Number(volume) || 0 };
  });
  return {
    devices: [{ id: 'default', name: '系统默认输出' }],
    sessions: rows
  };
}

async function setApp(id, volume) {
  const pid = Number(id);
  if (!Number.isInteger(pid) || pid <= 0) throw new Error('invalid-app');
  const level = Math.max(0, Math.min(100, Number(volume) || 0)) / 100;
  await run(`${AUDIO_SCRIPT}; [DeskpadAudio]::SetApp(${pid}, ${level})`);
  return { id, volume: Math.round(level * 100) };
}

module.exports = { sessions, setApp };
