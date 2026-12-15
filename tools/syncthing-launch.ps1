# Started by the task "\Syncthing (save sync)" (tools/syncthing-boot-task.ps1 installs it as
# C:\ProgramData\SyncthingBoot\syncthing-launch.ps1). An S4U task for an administrator gets that
# account's full admin token, even with RunLevel Limited (incident 2026-12-06, AcctBridge). So this
# script doesn't run Syncthing with the task's token. It starts syncthing.exe with a reduced one, the
# AcctBridge runner's: Safer "normal user" (Administrators deny-only, privileges stripped) at Medium
# integrity. If that token can't be made, Syncthing doesn't start.
# Syncthing runs in a job object that is killed when this script ends, so stopping the task stops it.
# This script runs with the admin token, so it lives in a folder only Administrators and SYSTEM can
# change, and it points TEMP there too (Add-Type compiles through TEMP). Syncthing itself gets a TEMP
# in its home folder instead, which it can write (incident 2026-12-14). Log: launch.log beside it.
param(
  [Parameter(Mandatory = $true)][string]$SyncthingExe,
  [Parameter(Mandatory = $true)][string]$HomeDir
)
# First, before any cmdlet autoloads: only the machine module paths. PowerShell puts the user's
# Documents\WindowsPowerShell\Modules first, and a module planted there (say a fake
# Microsoft.PowerShell.Utility) would run with the admin token. Tested 2026-12-06.
$env:PSModulePath = [Environment]::GetEnvironmentVariable('PSModulePath', 'Machine')
$base = Split-Path -Parent $MyInvocation.MyCommand.Path
$log  = Join-Path $base 'launch.log'
function Write-Log([string]$m) { "$((Get-Date).ToString('s')) $m" | Out-File -FilePath $log -Encoding utf8 -Append }
if ((Test-Path $log) -and (Get-Item $log).Length -gt 1MB) { Move-Item $log "$log.old" -Force }

$tmp = Join-Path $base 'tmp'
New-Item -ItemType Directory -Force $tmp | Out-Null
$env:TEMP = $tmp; $env:TMP = $tmp

$cs = @'
using System;
using System.ComponentModel;
using System.Runtime.InteropServices;
public static class SyncthingLua {
  [StructLayout(LayoutKind.Sequential, CharSet = CharSet.Unicode)]
  struct STARTUPINFO { public int cb; public string lpReserved; public string lpDesktop; public string lpTitle;
    public int dwX, dwY, dwXSize, dwYSize, dwXCountChars, dwYCountChars, dwFillAttribute, dwFlags;
    public short wShowWindow, cbReserved2; public IntPtr lpReserved2, hStdInput, hStdOutput, hStdError; }
  [StructLayout(LayoutKind.Sequential)]
  struct PROCESS_INFORMATION { public IntPtr hProcess, hThread; public int dwProcessId, dwThreadId; }
  [StructLayout(LayoutKind.Sequential)]
  struct SID_AND_ATTRIBUTES { public IntPtr Sid; public uint Attributes; }
  [StructLayout(LayoutKind.Sequential)]
  struct JOBOBJECT_BASIC_LIMIT_INFORMATION { public long PerProcessUserTimeLimit, PerJobUserTimeLimit; public uint LimitFlags;
    public UIntPtr MinimumWorkingSetSize, MaximumWorkingSetSize; public uint ActiveProcessLimit; public UIntPtr Affinity;
    public uint PriorityClass, SchedulingClass; }
  [StructLayout(LayoutKind.Sequential)]
  struct IO_COUNTERS { public ulong R, W, O, RB, WB, OB; }
  [StructLayout(LayoutKind.Sequential)]
  struct JOBOBJECT_EXTENDED_LIMIT_INFORMATION { public JOBOBJECT_BASIC_LIMIT_INFORMATION Basic; public IO_COUNTERS Io;
    public UIntPtr ProcessMemoryLimit, JobMemoryLimit, PeakProcessMemoryUsed, PeakJobMemoryUsed; }
  [DllImport("advapi32.dll", SetLastError = true)] static extern bool SaferCreateLevel(uint scope, uint level, uint openFlags, out IntPtr hLevel, IntPtr reserved);
  [DllImport("advapi32.dll", SetLastError = true)] static extern bool SaferComputeTokenFromLevel(IntPtr hLevel, IntPtr inToken, out IntPtr outToken, uint flags, IntPtr reserved);
  [DllImport("advapi32.dll", SetLastError = true)] static extern bool SaferCloseLevel(IntPtr hLevel);
  [DllImport("advapi32.dll", SetLastError = true, CharSet = CharSet.Unicode)] static extern bool ConvertStringSidToSid(string s, out IntPtr sid);
  [DllImport("advapi32.dll")] static extern int GetLengthSid(IntPtr sid);
  [DllImport("advapi32.dll", SetLastError = true)] static extern bool SetTokenInformation(IntPtr token, int cls, ref SID_AND_ATTRIBUTES info, int len);
  [DllImport("advapi32.dll", SetLastError = true, CharSet = CharSet.Unicode)] static extern bool CreateProcessAsUser(IntPtr token, string app, string cmd, IntPtr pa, IntPtr ta, bool inherit, uint flags, IntPtr env, string dir, ref STARTUPINFO si, out PROCESS_INFORMATION pi);
  [DllImport("kernel32.dll", SetLastError = true, CharSet = CharSet.Unicode)] static extern IntPtr CreateJobObject(IntPtr sa, string name);
  [DllImport("kernel32.dll", SetLastError = true)] static extern bool SetInformationJobObject(IntPtr job, int cls, ref JOBOBJECT_EXTENDED_LIMIT_INFORMATION info, int len);
  [DllImport("kernel32.dll", SetLastError = true)] static extern bool AssignProcessToJobObject(IntPtr job, IntPtr proc);
  [DllImport("kernel32.dll", SetLastError = true)] static extern uint ResumeThread(IntPtr thread);
  [DllImport("kernel32.dll", SetLastError = true)] static extern uint WaitForSingleObject(IntPtr h, uint ms);
  [DllImport("kernel32.dll", SetLastError = true)] static extern bool GetExitCodeProcess(IntPtr h, out uint code);
  [DllImport("kernel32.dll", SetLastError = true)] static extern bool TerminateProcess(IntPtr h, uint code);
  [DllImport("kernel32.dll")] static extern bool CloseHandle(IntPtr h);
  [DllImport("kernel32.dll")] static extern IntPtr LocalFree(IntPtr h);

  public static string Note = "";
  static IntPtr job = IntPtr.Zero, proc = IntPtr.Zero;

  // Starts cmd with the reduced token, in a kill-on-close job, and returns its PID.
  public static int Start(string cmd, string dir) {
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

      job = CreateJobObject(IntPtr.Zero, null);
      if (job == IntPtr.Zero) throw new Win32Exception(Marshal.GetLastWin32Error(), "CreateJobObject");
      JOBOBJECT_EXTENDED_LIMIT_INFORMATION li = new JOBOBJECT_EXTENDED_LIMIT_INFORMATION();
      li.Basic.LimitFlags = 0x2000; // JOB_OBJECT_LIMIT_KILL_ON_JOB_CLOSE
      if (!SetInformationJobObject(job, 9, ref li, Marshal.SizeOf(typeof(JOBOBJECT_EXTENDED_LIMIT_INFORMATION))))
        throw new Win32Exception(Marshal.GetLastWin32Error(), "SetInformationJobObject");

      STARTUPINFO si = new STARTUPINFO(); si.cb = Marshal.SizeOf(typeof(STARTUPINFO));
      PROCESS_INFORMATION pi;
      // CREATE_SUSPENDED | CREATE_NO_WINDOW: suspended, so it's in the job before it can start children.
      if (!CreateProcessAsUser(token, null, cmd, IntPtr.Zero, IntPtr.Zero, false, 0x08000004, IntPtr.Zero, dir, ref si, out pi))
        throw new Win32Exception(Marshal.GetLastWin32Error(), "CreateProcessAsUser");
      proc = pi.hProcess;
      if (!AssignProcessToJobObject(job, pi.hProcess))
        Note = "AssignProcessToJobObject failed (" + Marshal.GetLastWin32Error() + "): stopping the task won't stop Syncthing";
      ResumeThread(pi.hThread);
      CloseHandle(pi.hThread);
      return pi.dwProcessId;
    } finally { CloseHandle(token); }
  }

  // Waits for it to exit, then closes the job, which kills anything it left running.
  public static int Wait() {
    WaitForSingleObject(proc, 0xFFFFFFFF);
    uint code; GetExitCodeProcess(proc, out code);
    CloseHandle(proc); CloseHandle(job);
    return unchecked((int)code);
  }
}
'@

$cmd = "`"$SyncthingExe`" serve --no-browser --home=`"$HomeDir`" --log-file=`"$HomeDir\syncthing.log`""
try {
  Add-Type -TypeDefinition $cs
  # Syncthing inherits this environment. The reduced token can't write to the protected TEMP above,
  # and SQLite needs a temp file for a big index update: every connection then dropped with "unable
  # to open database file" (incident 2026-12-14). So once Add-Type has compiled, Syncthing gets a
  # TEMP inside its own home folder, which only its account and Administrators can reach.
  $childTmp = Join-Path $HomeDir 'tmp'
  New-Item -ItemType Directory -Force $childTmp | Out-Null
  $env:TEMP = $childTmp; $env:TMP = $childTmp
  $p = [SyncthingLua]::Start($cmd, $HomeDir)
  Write-Log "started pid $p (reduced token): $cmd"
  if ([SyncthingLua]::Note) { Write-Log ([SyncthingLua]::Note) }
} catch {
  Write-Log "not started: $($_.Exception.Message)"
  exit 1
}
$code = [SyncthingLua]::Wait()
Write-Log "syncthing pid $p exited with $code"
exit $code
