# AcctBridge runner v2 (follow-up 103). Runs in\step.ps1 with a reduced token: Safer "normal user"
# (Administrators deny-only, privileges stripped) at Medium integrity. If that token can't be made,
# the step does not run. Output: out\step.txt; status: out\done.txt.
$base = Split-Path -Parent $MyInvocation.MyCommand.Path
$out = Join-Path $base 'out'
Get-ChildItem -LiteralPath $out -File | Remove-Item -Force
$log = Join-Path $out 'step.txt'
$step = Join-Path $base 'in\step.ps1'
$cs = @'
using System;
using System.ComponentModel;
using System.Runtime.InteropServices;
public static class AcctBridgeLua {
  [StructLayout(LayoutKind.Sequential, CharSet = CharSet.Unicode)]
  struct STARTUPINFO { public int cb; public string lpReserved; public string lpDesktop; public string lpTitle;
    public int dwX, dwY, dwXSize, dwYSize, dwXCountChars, dwYCountChars, dwFillAttribute, dwFlags;
    public short wShowWindow, cbReserved2; public IntPtr lpReserved2, hStdInput, hStdOutput, hStdError; }
  [StructLayout(LayoutKind.Sequential)]
  struct PROCESS_INFORMATION { public IntPtr hProcess, hThread; public int dwProcessId, dwThreadId; }
  [StructLayout(LayoutKind.Sequential)]
  struct SID_AND_ATTRIBUTES { public IntPtr Sid; public uint Attributes; }
  [DllImport("advapi32.dll", SetLastError = true)] static extern bool SaferCreateLevel(uint scope, uint level, uint openFlags, out IntPtr hLevel, IntPtr reserved);
  [DllImport("advapi32.dll", SetLastError = true)] static extern bool SaferComputeTokenFromLevel(IntPtr hLevel, IntPtr inToken, out IntPtr outToken, uint flags, IntPtr reserved);
  [DllImport("advapi32.dll", SetLastError = true)] static extern bool SaferCloseLevel(IntPtr hLevel);
  [DllImport("advapi32.dll", SetLastError = true, CharSet = CharSet.Unicode)] static extern bool ConvertStringSidToSid(string s, out IntPtr sid);
  [DllImport("advapi32.dll")] static extern int GetLengthSid(IntPtr sid);
  [DllImport("advapi32.dll", SetLastError = true)] static extern bool SetTokenInformation(IntPtr token, int cls, ref SID_AND_ATTRIBUTES info, int len);
  [DllImport("advapi32.dll", SetLastError = true, CharSet = CharSet.Unicode)] static extern bool CreateProcessAsUser(IntPtr token, string app, string cmd, IntPtr pa, IntPtr ta, bool inherit, uint flags, IntPtr env, string dir, ref STARTUPINFO si, out PROCESS_INFORMATION pi);
  [DllImport("kernel32.dll", SetLastError = true)] static extern uint WaitForSingleObject(IntPtr h, uint ms);
  [DllImport("kernel32.dll", SetLastError = true)] static extern bool GetExitCodeProcess(IntPtr h, out uint code);
  [DllImport("kernel32.dll", SetLastError = true)] static extern bool TerminateProcess(IntPtr h, uint code);
  [DllImport("kernel32.dll")] static extern bool CloseHandle(IntPtr h);
  [DllImport("kernel32.dll")] static extern IntPtr LocalFree(IntPtr h);

  public static int Run(string cmd, string dir, uint timeoutMs) {
    IntPtr level, token, sid;
    if (!SaferCreateLevel(2, 0x20000, 1, out level, IntPtr.Zero)) throw new Win32Exception(Marshal.GetLastWin32Error(), "SaferCreateLevel");
    try {
      if (!SaferComputeTokenFromLevel(level, IntPtr.Zero, out token, 0, IntPtr.Zero)) throw new Win32Exception(Marshal.GetLastWin32Error(), "SaferComputeTokenFromLevel");
    } finally { SaferCloseLevel(level); }
    try {
      if (!ConvertStringSidToSid("S-1-16-8192", out sid)) throw new Win32Exception(Marshal.GetLastWin32Error(), "ConvertStringSidToSid");
      try {
        SID_AND_ATTRIBUTES tml = new SID_AND_ATTRIBUTES(); tml.Sid = sid; tml.Attributes = 0x20;
        int len = Marshal.SizeOf(typeof(SID_AND_ATTRIBUTES)) + GetLengthSid(sid);
        if (!SetTokenInformation(token, 25, ref tml, len)) throw new Win32Exception(Marshal.GetLastWin32Error(), "SetTokenInformation(IntegrityLevel)");
      } finally { LocalFree(sid); }
      STARTUPINFO si = new STARTUPINFO(); si.cb = Marshal.SizeOf(typeof(STARTUPINFO));
      PROCESS_INFORMATION pi;
      if (!CreateProcessAsUser(token, null, cmd, IntPtr.Zero, IntPtr.Zero, false, 0x08000000, IntPtr.Zero, dir, ref si, out pi)) throw new Win32Exception(Marshal.GetLastWin32Error(), "CreateProcessAsUser");
      try {
        if (WaitForSingleObject(pi.hProcess, timeoutMs) != 0) { TerminateProcess(pi.hProcess, 1); throw new TimeoutException("step timed out and was stopped"); }
        uint code; GetExitCodeProcess(pi.hProcess, out code);
        return unchecked((int)code);
      } finally { CloseHandle(pi.hProcess); CloseHandle(pi.hThread); }
    } finally { CloseHandle(token); }
  }
}
'@
$inner = @'
try { & '__STEP__' *>&1 | Out-File -FilePath '__LOG__' -Encoding utf8 -Width 300 }
catch { $_ | Out-File -FilePath '__LOG__' -Encoding utf8 -Append; exit 1 }
exit 0
'@
$inner = $inner.Replace('__STEP__', $step).Replace('__LOG__', $log)
$enc = [Convert]::ToBase64String([Text.Encoding]::Unicode.GetBytes($inner))
$status = 'error'
try {
  Add-Type -TypeDefinition $cs
  $code = [AcctBridgeLua]::Run("powershell.exe -NoProfile -NonInteractive -ExecutionPolicy Bypass -EncodedCommand $enc", $base, 1500000)
  if ($code -eq 0) { $status = 'ok' } else { $status = "exit=$code" }
} catch { "runner: $($_.Exception.Message)" | Out-File -FilePath $log -Encoding utf8 -Append; $status = 'error' }
"status=$status end=$((Get-Date).ToString('s'))" | Out-File -FilePath (Join-Path $out 'done.txt') -Encoding ascii
