# VN display check for the Surface's Windows: what scale and mode a game really gets.
# Read-only. Written for docs/runbooks/vn-display-wrong-on-surface.md.
# Run in Windows PowerShell 5.1 as the account that plays the game (alice), not elevated,
# with the game closed:
#   powershell -NoProfile -ExecutionPolicy Bypass -File <this file> -Exe "C:\Games\<Title>\<game>.exe" |
#     Tee-Object "$HOME\paste-out\vn-display-check.txt"   (the runbook's block creates the folder)
# Then start the game from its wrapped Desktop shortcut, reproduce the problem (switch to full
# screen, say), and quit from inside the game. The log stops when the game closes, or after -Minutes.
# Keep this file ASCII: PowerShell 5.1 reads BOM-less UTF-8 as code page 932 on this laptop.
param(
  [Parameter(Mandatory = $true)][string]$Exe,
  [int]$Minutes = 5
)

$name = [IO.Path]::GetFileNameWithoutExtension($Exe)

'--- manifest DPI settings of ' + $Exe
$t = [Text.Encoding]::ASCII.GetString([IO.File]::ReadAllBytes($Exe))
$hits = [regex]::Matches($t, '(?i)<dpiAware[^>]*>[^<]*</dpiAware>|<dpiAwareness[^>]*>[^<]*</dpiAwareness>') | ForEach-Object { $_.Value -replace ' xmlns="[^"]*"', '' }
if ($hits) { $hits } else { 'none (DPI-unaware, unless a compat layer says otherwise)' }

'--- compat layers for it (no ~ = written by the Program Compatibility Assistant)'
foreach ($k in 'HKCU:\Software\Microsoft\Windows NT\CurrentVersion\AppCompatFlags\Layers', 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\AppCompatFlags\Layers') {
  $v = (Get-ItemProperty $k -ErrorAction SilentlyContinue).$Exe
  if ($v) { "$k : $v" }
}

'--- Program Compatibility Assistant DPI fixes, and fixes naming this exe, in the last 30 days'
# A fix for a wrapped game names ludusavi.exe, the program that started it, so DPI fixes are listed whatever exe they name.
Get-WinEvent -LogName 'Microsoft-Windows-Application-Experience/Program-Compatibility-Assistant' -MaxEvents 500 -ErrorAction SilentlyContinue |
  Where-Object { $_.TimeCreated -gt (Get-Date).AddDays(-30) -and ($_.Message -match '(?i)DPI' -or $_.Message -like "*$name*") } |
  ForEach-Object { '{0}  {1}  {2}' -f $_.TimeCreated, $_.Id, ($_.Message -replace '\s+', ' ') }

Add-Type @'
using System; using System.Text; using System.Runtime.InteropServices; using System.Collections.Generic;
public class VnDisplayCheck {
  [StructLayout(LayoutKind.Sequential, CharSet=CharSet.Unicode)]
  public struct DEVMODE { [MarshalAs(UnmanagedType.ByValTStr, SizeConst=32)] public string dmDeviceName; public short dmSpecVersion, dmDriverVersion, dmSize, dmDriverExtra; public int dmFields, dmPositionX, dmPositionY, dmDisplayOrientation, dmDisplayFixedOutput; public short dmColor, dmDuplex, dmYResolution, dmTTOption, dmCollate; [MarshalAs(UnmanagedType.ByValTStr, SizeConst=32)] public string dmFormName; public short dmLogPixels; public int dmBitsPerPel, dmPelsWidth, dmPelsHeight, dmDisplayFlags, dmDisplayFrequency, dmICMMethod, dmICMIntent, dmMediaType, dmDitherType, dmReserved1, dmReserved2, dmPanningWidth, dmPanningHeight; }
  [StructLayout(LayoutKind.Sequential, CharSet=CharSet.Unicode)]
  public struct DISPLAY_DEVICE { public int cb; [MarshalAs(UnmanagedType.ByValTStr, SizeConst=32)] public string DeviceName; [MarshalAs(UnmanagedType.ByValTStr, SizeConst=128)] public string DeviceString; public int StateFlags; [MarshalAs(UnmanagedType.ByValTStr, SizeConst=128)] public string DeviceID; [MarshalAs(UnmanagedType.ByValTStr, SizeConst=128)] public string DeviceKey; }
  public struct RECT { public int L, T, R, B; }
  [DllImport("user32.dll", CharSet=CharSet.Unicode)] static extern bool EnumDisplaySettings(string dev, int mode, ref DEVMODE dm);
  [DllImport("user32.dll", CharSet=CharSet.Unicode)] static extern bool EnumDisplayDevices(string dev, int i, ref DISPLAY_DEVICE dd, int flags);
  [DllImport("user32.dll")] static extern IntPtr SetThreadDpiAwarenessContext(IntPtr c);
  [DllImport("user32.dll")] static extern bool GetWindowRect(IntPtr h, out RECT r);
  [DllImport("user32.dll")] static extern IntPtr MonitorFromWindow(IntPtr h, int f);
  [DllImport("shcore.dll")] static extern int GetDpiForMonitor(IntPtr m, int t, out uint x, out uint y);
  [DllImport("user32.dll")] static extern IntPtr GetWindowDpiAwarenessContext(IntPtr h);
  [DllImport("user32.dll")] static extern int GetAwarenessFromDpiAwarenessContext(IntPtr c);
  [DllImport("user32.dll")] static extern uint GetDpiForWindow(IntPtr h);
  static DEVMODE Mode(string dev, int i, out bool ok) { var m = new DEVMODE(); m.dmSize = (short)Marshal.SizeOf(m); ok = EnumDisplaySettings(dev, i, ref m); return m; }
  // Called from C#, not PowerShell, so the null device name stays null (PowerShell would pass "").
  public static string Attached(out string first) {
    var sb = new StringBuilder(); first = null; bool ok;
    for (int i = 0; ; i++) {
      var d = new DISPLAY_DEVICE(); d.cb = Marshal.SizeOf(d);
      if (!EnumDisplayDevices(null, i, ref d, 0)) break;
      if ((d.StateFlags & 1) == 0) continue;
      if (first == null) first = d.DeviceName;
      var m = Mode(d.DeviceName, -1, out ok);
      sb.AppendLine(d.DeviceName + "  " + d.DeviceString + "  now " + m.dmPelsWidth + "x" + m.dmPelsHeight + " @" + m.dmDisplayFrequency + " Hz");
    }
    return sb.ToString();
  }
  public static string Modes(string dev) {
    var set = new SortedSet<long>(); bool ok;
    for (int i = 0; ; i++) { var m = Mode(dev, i, out ok); if (!ok) break; set.Add((long)m.dmPelsWidth * 100000 + m.dmPelsHeight); }
    var l = new List<string>(); foreach (var v in set) l.Add((v / 100000) + "x" + (v % 100000));
    return string.Join(", ", l.ToArray());
  }
  public static string Current(string dev) { bool ok; var m = Mode(dev, -1, out ok); return m.dmPelsWidth + "x" + m.dmPelsHeight; }
  public static string Win(IntPtr h) {
    IntPtr old = SetThreadDpiAwarenessContext(new IntPtr(-4));
    RECT r; GetWindowRect(h, out r); uint x, y; GetDpiForMonitor(MonitorFromWindow(h, 2), 0, out x, out y);
    string s = "window at " + r.L + "," + r.T + " size " + (r.R - r.L) + "x" + (r.B - r.T) + "  monitor DPI " + x + "  window DPI " + GetDpiForWindow(h) + "  awareness " + GetAwarenessFromDpiAwarenessContext(GetWindowDpiAwarenessContext(h));
    SetThreadDpiAwarenessContext(old); return s;
  }
}
'@ -ErrorAction SilentlyContinue

$panel = $null
'--- displays attached to the desktop (more than one = a VDD or second screen is active)'
[VnDisplayCheck]::Attached([ref]$panel)
"--- modes $panel offers"
[VnDisplayCheck]::Modes($panel)
''
"NOW: start $name from its Desktop shortcut, reproduce the problem, then quit from inside the game."
'(awareness: 0 = unaware, 1 = system-aware, 2 = per-monitor. Window DPI above monitor DPI = Windows shrinks the window.)'
$last = ''; $seen = $false; $end = (Get-Date).AddMinutes($Minutes)
while ((Get-Date) -lt $end) {
  $w = Get-Process $name -ErrorAction SilentlyContinue | Where-Object { $_.MainWindowHandle -ne 0 } | Select-Object -First 1
  if ($w) { $seen = $true } elseif ($seen -and -not (Get-Process $name -ErrorAction SilentlyContinue)) { (Get-Date -Format 'HH:mm:ss') + '  game closed'; break }
  $line = 'panel ' + [VnDisplayCheck]::Current($panel) + '  |  ' + $(if ($w) { [VnDisplayCheck]::Win($w.MainWindowHandle) } else { 'no game window' })
  if ($line -ne $last) { (Get-Date -Format 'HH:mm:ss') + '  ' + $line; $last = $line }
  Start-Sleep -Milliseconds 500
}
