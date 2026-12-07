'use strict';

const { execFile } = require('child_process');

const SCRIPT = String.raw`
[Console]::OutputEncoding = New-Object System.Text.UTF8Encoding($false)
$OutputEncoding = [Console]::OutputEncoding
Add-Type -AssemblyName System.Runtime.WindowsRuntime
[Windows.Media.Control.GlobalSystemMediaTransportControlsSessionManager, Windows.Media.Control, ContentType=WindowsRuntime] | Out-Null
$asTaskGeneric = ([System.WindowsRuntimeSystemExtensions].GetMethods() | Where-Object {
  $_.Name -eq 'AsTask' -and $_.GetParameters().Count -eq 1 -and $_.GetParameters()[0].ParameterType.Name -like 'IAsyncOperation*'
})[0]
function Await($WinRtTask, $ResultType) {
  $asTask = $asTaskGeneric.MakeGenericMethod($ResultType)
  $netTask = $asTask.Invoke($null, @($WinRtTask))
  $netTask.Wait(-1) | Out-Null
  $netTask.Result
}
$manager = Await ([Windows.Media.Control.GlobalSystemMediaTransportControlsSessionManager]::RequestAsync()) ([Windows.Media.Control.GlobalSystemMediaTransportControlsSessionManager])
$session = $manager.GetCurrentSession()
if ($null -eq $session) {
  '{"title":"","artist":"","progress":0,"duration":0,"playing":false}'
  exit
}
$props = Await ($session.TryGetMediaPropertiesAsync()) ([Windows.Media.Control.GlobalSystemMediaTransportControlsSessionMediaProperties])
$timeline = $session.GetTimelineProperties()
$playback = $session.GetPlaybackInfo()
@{
  title = $props.Title
  artist = $props.Artist
  progress = $timeline.Position.TotalSeconds
  duration = $timeline.EndTime.TotalSeconds
  playing = ($playback.PlaybackStatus.ToString() -eq 'Playing')
} | ConvertTo-Json -Compress
`;

function info() {
  return new Promise((resolve) => {
    execFile('powershell.exe', ['-NoProfile', '-NonInteractive', '-ExecutionPolicy', 'Bypass', '-Command', SCRIPT], {
      windowsHide: true,
      timeout: 8000,
      maxBuffer: 1024 * 1024
    }, (error, stdout) => {
      if (error) return resolve({ title: '', artist: '', progress: 0, duration: 0, playing: false });
      try {
        const data = JSON.parse(String(stdout || '').trim());
        const clean = (value) => String(value || '').replace(/\uFFFD/g, '').trim();
        data.title = clean(data.title);
        data.artist = clean(data.artist);
        resolve(data);
      } catch {
        resolve({ title: '', artist: '', progress: 0, duration: 0, playing: false });
      }
    });
  });
}

module.exports = { info };
