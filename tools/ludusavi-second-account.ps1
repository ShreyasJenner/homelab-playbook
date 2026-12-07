<#
.SYNOPSIS
  Sets up Ludusavi in a second Windows account, so its games restore from and back up to the
  same backups as the first account's (alice's).

.DESCRIPTION
  Ludusavi's config, the wrapped shortcuts and the PATH entry are per account. Backups record
  profile paths as the first account's (C:/Users/alice/...), on both laptops. A second account
  needs a bidirectional redirect C:/Users/<second> <-> C:/Users/<first>: on backup it writes the
  second account's paths as the first's, so both accounts and both laptops share one set of
  backups; on restore it maps them back into the second account's profile.

  Two steps, in two accounts. The second account can't read the first one's profile, so the
  files go through C:\Users\Public\ludusavi-handoff\:

  1. In the first account (alice):
       ludusavi-second-account.ps1 -Stage -Shortcut "Add game.lnk,Remove game.lnk,RimWorld.lnk"
     Copies %APPDATA%\ludusavi\config.yaml and the named Desktop shortcuts there, with the
     account's name and where its Documents folder is.

  2. In the second account:
       ludusavi-second-account.ps1 [-Restore "RimWorld,<another title>"] [-Apply]
     Dry run without -Apply: it checks that this account can write to C:\GameSaves\ludusavi and
     C:\Games, that its Documents folder is where the first account's is (OneDrive would break
     the redirect), and what each -Restore game would restore. With -Apply it:
       - writes %APPDATA%\ludusavi\config.yaml from the staged copy plus the redirect (a config
         already there is kept as config.yaml.bak-<date>);
       - adds C:\Tools\ludusavi to the user PATH, for addgame (old PATH in ~\user-path.bak-<date>.txt);
       - copies the staged shortcuts to this Desktop (it never overwrites one);
       - for each -Restore game: restores its newest backup, but only if this account has none of
         its save files yet or they're identical, then checks with a backup preview that every
         restored file is "Same".
     Transcript: C:\Users\Public\ludusavi-handoff\second-account-<user>-<timestamp>.txt

  Afterwards, delete the staged config.yaml and shortcuts from the handoff folder.
  This file must sit in C:\Tools\ludusavi (next to addgame.cmd), so both accounts can run it.
#>
[CmdletBinding()]
param(
  [switch]$Stage,
  [string[]]$Shortcut  = @('Add game.lnk', 'Remove game.lnk'),
  [switch]$Apply,
  [string[]]$Restore   = @(),
  [string]$Handoff     = 'C:\Users\Public\ludusavi-handoff',
  [string]$Ludusavi    = 'C:\Tools\ludusavi\ludusavi.exe',
  [string]$BackupRoot  = 'C:\GameSaves\ludusavi',
  [string]$GamesRoot   = 'C:\Games'
)

$ErrorActionPreference = 'Stop'
$env:__COMPAT_LAYER = 'RunAsInvoker'   # ignore a "Run as administrator" flag on ludusavi.exe
# powershell -File passes a list as one string: accept "A.lnk,B.lnk" as well as 'A.lnk','B.lnk'.
function Split-List([string[]]$l) { @($l | ForEach-Object { $_ -split ',' } | ForEach-Object { $_.Trim().Trim("'", '"') } | Where-Object { $_ }) }
$Shortcut = Split-List $Shortcut
$Restore  = Split-List $Restore
$date    = Get-Date -Format 'yyyyMMdd'
$stamp   = Get-Date -Format 'yyyyMMdd-HHmmss'
$cfgDir  = Join-Path $env:APPDATA 'ludusavi'
$cfg     = Join-Path $cfgDir 'config.yaml'
$desktop = [Environment]::GetFolderPath('Desktop')
$utf8    = New-Object Text.UTF8Encoding $false
$undo    = New-Object System.Collections.Generic.List[string]

function Get-DocsRel {
  $d = [Environment]::GetFolderPath('MyDocuments')
  if ($d.StartsWith("$HOME\", [StringComparison]::OrdinalIgnoreCase)) { $d.Substring($HOME.Length + 1) } else { $d }
}
function Invoke-LudusaviApi([string[]]$ArgList) {
  $out = & $Ludusavi @ArgList 2>$null
  if (-not $out) { return $null }
  ($out -join "`n") | ConvertFrom-Json
}
function Get-GameFiles($data, [string]$Title) {
  if (-not $data -or -not $data.games -or -not $data.games.$Title) { return @() }
  @($data.games.$Title.files.PSObject.Properties | ForEach-Object { [pscustomobject]@{ Path = $_.Name; Change = $_.Value.change } })
}
function Test-CanModify([string]$Path) {
  $id   = [Security.Principal.WindowsIdentity]::GetCurrent()
  $sids = @($id.User.Value) + @($id.Groups | ForEach-Object { $_.Value })
  $need = [Security.AccessControl.FileSystemRights]::Modify
  foreach ($a in (Get-Acl $Path).Access) {
    if ($a.AccessControlType -ne 'Allow') { continue }
    try { $sid = $a.IdentityReference.Translate([Security.Principal.SecurityIdentifier]).Value } catch { continue }
    if ($sids -contains $sid -and (($a.FileSystemRights -band $need) -eq $need)) { return $true }
  }
  $false
}

# ---------------- step 1: stage, in the first account ----------------
if ($Stage) {
  if (-not (Test-Path $cfg)) { throw "No Ludusavi config at $cfg." }
  if (-not (Select-String -Path $cfg -Pattern '^redirects: \[\]\s*$' -Quiet)) { throw "$cfg already has redirects; stage from the account whose paths the backups use." }
  New-Item -ItemType Directory -Force $Handoff | Out-Null
  Copy-Item $cfg (Join-Path $Handoff 'config.yaml') -Force
  foreach ($s in $Shortcut) {
    $p = Join-Path $desktop $s
    if (-not (Test-Path $p)) { throw "No shortcut $p." }
    Copy-Item $p $Handoff -Force
  }
  [IO.File]::WriteAllText((Join-Path $Handoff 'source.json'),
    (@{ user = $env:USERNAME; docsRel = (Get-DocsRel); shortcuts = $Shortcut; staged = (Get-Date -Format s) } | ConvertTo-Json), $utf8)
  "Staged in ${Handoff}: config.yaml, source.json, " + ($Shortcut -join ', ')
  "Next: sign in to the second account and run"
  "  powershell -NoProfile -ExecutionPolicy Bypass -File `"$PSCommandPath`" [-Restore '<game>'] -Apply"
  return
}

# ---------------- step 2: the second account ----------------
if (-not (Test-Path (Join-Path $Handoff 'source.json'))) { throw "Nothing staged in $Handoff. Run -Stage in the first account first." }
Start-Transcript (Join-Path $Handoff "second-account-$env:USERNAME-$stamp.txt") | Out-Null
try {
  $src = Get-Content (Join-Path $Handoff 'source.json') -Raw | ConvertFrom-Json
  if ($src.user -eq $env:USERNAME) { throw 'This is the account that staged. Run this step in the second account.' }
  $from = "C:/Users/$($src.user)"; $to = "C:/Users/$env:USERNAME"
  if ($HOME -ne "C:\Users\$env:USERNAME") { throw "This profile is $HOME, not C:\Users\$env:USERNAME; the redirect would be wrong." }

  "== checks (account $env:USERNAME, first account $($src.user), staged $($src.staged))"
  $docs = Get-DocsRel
  "Documents:           $docs (first account: $($src.docsRel))"
  if ($docs -ne $src.docsRel) { throw 'Documents is in a different place than in the first account (OneDrive?). Fix that first, or add a second redirect by hand.' }
  foreach ($p in $BackupRoot, $GamesRoot) {
    $m = Test-CanModify $p
    "can modify:          $p = $m"
    if (-not $m) { throw "This account can't write to $p." }
  }
  "own config:          " + (Test-Path $cfg)
  $staged = [IO.File]::ReadAllText((Join-Path $Handoff 'config.yaml'))
  if ($staged -notmatch '(?m)^redirects: \[\]\r?$') { throw 'The staged config has redirects already.' }
  $newCfg = $staged -replace '(?m)^redirects: \[\]\r?$', "redirects:`n  - kind: bidirectional`n    source: `"$to`"`n    target: `"$from`""
  $userPath = [Environment]::GetEnvironmentVariable('Path', 'User')
  $hasPath  = ($userPath -split ';') -contains 'C:\Tools\ludusavi'
  "PATH has ludusavi:   $hasPath"
  $lnks = @(Get-ChildItem $Handoff -Filter *.lnk)
  foreach ($l in $lnks) { "shortcut:            $($l.Name)  already on Desktop=$(Test-Path (Join-Path $desktop $l.Name))" }

  if (-not $Apply) {
    "== dry run: the redirect that would be added"
    "  - kind: bidirectional / source: $to / target: $from"
    foreach ($g in $Restore) { "restore $g`: run with -Apply (the preview needs the redirect in place)" }
    "`nDry run. Run again with -Apply."
    return
  }

  "== config"
  New-Item -ItemType Directory -Force $cfgDir | Out-Null
  if (Test-Path $cfg) {
    Copy-Item $cfg "$cfg.bak-$date" -Force
    $undo.Add("Copy-Item `"$cfg.bak-$date`" `"$cfg`" -Force")
  } else {
    $undo.Add("Remove-Item `"$cfg`"")
  }
  [IO.File]::WriteAllText($cfg, $newCfg, $utf8)
  $shown = & $Ludusavi config show 2>&1 | Select-String -Pattern 'kind:|source:|target:|path: "C:/GameSaves' | ForEach-Object { $_.Line.Trim() }
  $shown
  if (-not ($shown -match [regex]::Escape("source: `"$to`"")) -or -not ($shown -match [regex]::Escape("target: `"$from`""))) { throw 'ludusavi config show does not list the redirect.' }

  "== PATH"
  if (-not $hasPath) {
    [IO.File]::WriteAllText("$HOME\user-path.bak-$date.txt", [string]$userPath, $utf8)
    [Environment]::SetEnvironmentVariable('Path', ((@($userPath -split ';' | Where-Object { $_ }) + 'C:\Tools\ludusavi') -join ';'), 'User')
    'added C:\Tools\ludusavi'
    $undo.Add("[Environment]::SetEnvironmentVariable('Path', (Get-Content `"$HOME\user-path.bak-$date.txt`" -Raw), 'User')")
  } else { 'already there' }

  "== shortcuts"
  foreach ($l in $lnks) {
    $dst = Join-Path $desktop $l.Name
    if (Test-Path $dst) { "kept existing $dst" } else { Copy-Item $l.FullName $dst; "copied $dst"; $undo.Add("Remove-Item `"$dst`"") }
  }

  foreach ($g in $Restore) {
    "== restore $g"
    $pre = Get-GameFiles (Invoke-LudusaviApi @('restore', '--preview', '--api', $g)) $g
    if (-not $pre.Count) { "no backup of $g found, skipped"; continue }
    $pre | Group-Object Change | ForEach-Object { "  {0}: {1}" -f $_.Name, $_.Count }
    $pre | Select-Object -First 2 | ForEach-Object { "  e.g. $($_.Path)" }
    $bad = @($pre | Where-Object { $_.Change -notin 'New', 'Same' })
    if ($bad.Count) { "  refused: this account already has different save files for $g; nothing restored"; $bad | ForEach-Object { "    $($_.Change) $($_.Path)" }; continue }
    if (@($pre | Where-Object { -not $_.Path.StartsWith("$to/", [StringComparison]::OrdinalIgnoreCase) }).Count) { "  refused: some files would not land under $to; nothing restored"; continue }
    & $Ludusavi restore --force $g | Out-Null
    "  ludusavi restore exit code: $LASTEXITCODE"
    $post = Get-GameFiles (Invoke-LudusaviApi @('backup', '--preview', '--api', $g)) $g
    $notSame = @($post | Where-Object { $_.Change -ne 'Same' })
    "  backup preview afterwards: $($post.Count) files, not Same: $($notSame.Count)"
    $notSame | ForEach-Object { "    $($_.Change) $($_.Path)" }
  }

  "`nUndo:"
  $undo | ForEach-Object { "  $_" }
  "Restored save files stay; delete them by hand if wanted."
} finally {
  Stop-Transcript | Out-Null
}
