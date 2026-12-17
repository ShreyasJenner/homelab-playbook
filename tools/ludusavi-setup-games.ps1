<#
.SYNOPSIS
  Sets up games in C:\Games for save sync (Ludusavi + Syncthing).

.DESCRIPTION
  The easy way in is addgame.cmd, next to this file: drag a game folder onto it, or run
  "addgame <folder or name>". It runs this script with -Apply for that one game.

  Dry run by default: it only reports what it would do. Add -Apply to make the changes.
  Give no game to go through every folder in C:\Games, or give folder names or paths.

  For each game it:
    0. If you gave a folder outside C:\Games: offers to move it to C:\Games\<name> (asks first;
       the same path on both laptops is what lets saves restore).
    1. Reports it as already set up if a wrapped Ludusavi shortcut for it is on the Desktop, the Start
       menu or the taskbar. A shortcut that wraps ludusavi-wait-game.ps1 counts by the exe after the
       script, and one that wraps the game's own script (Tsukihime's) by its -GameDir or Start in folder.
    2. Works out the game's Ludusavi title: exact title, the manifest's installDir, normalized
       title, then fuzzy matches (asks you to pick). If Ludusavi doesn't know the game, asks where
       its saves are (offering save-like folders it finds in the game folder, or you drag/type the
       path), turns that into a manifest path (<base>/..., <winAppData>/..., <winDocuments>/...,
       <home>/AppData/LocalLow/...) and adds the entry to vn-manifest.yaml after you confirm
       (a dated copy of the file goes to your home folder first).
    3. Previews a backup to see whether Ludusavi finds the saves, and lists the existing backups.
    4. Picks the game's exe: from an existing shortcut into the folder, else from the folder's
       exes (asks you when there's more than one).
    5. With -Apply:
         - moves the unwrapped shortcuts to the game to ~\ludusavi-retired-shortcuts-<date>\
           (a Public Desktop one needs admin: Windows asks);
         - makes the first backup, but only when saves exist and no backup does;
         - creates Desktop\<Title>.lnk:
             ludusavi wrap --name "<Title>" --force --ask-downgrade --gui -- "<exe>", Start in the exe's folder.
           With -WaitScript, the shortcut runs the game through ludusavi-wait-game.ps1 (next to this file)
           instead, which waits for every copy of the exe and then backs up without asking:
             ludusavi wrap --name "<Title>" --force --ask-downgrade --no-backup --gui -- "...\powershell.exe"
               -NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File "...\ludusavi-wait-game.ps1" "<exe>" -Title "<Title>"
           Use it for a game that restarts itself, or one played from a second Windows account (its
           Ludusavi redirect makes the quit's --ask-downgrade question come every time). Keep it to games
           played on one laptop: its backup at quit doesn't ask, so it can't warn that the other laptop's is newer.

  It warns about shortcuts that launch an exe of the same name from outside C:\Games (maybe an old copy).
  It writes a transcript to ~\paste-out\ludusavi-setup-<timestamp>.txt and prints undo lines at the end.

.EXAMPLE
  addgame RimWorld
  addgame "C:\Users\alice\Downloads\Some VN"
  addgame -WaitScript "Fields of Mistria"                                       # second-account game
  powershell -ExecutionPolicy Bypass -File .\ludusavi-setup-games.ps1            # dry run, all games
  powershell -ExecutionPolicy Bypass -File .\ludusavi-setup-games.ps1 -Apply RimWorld
#>
[CmdletBinding()]
param(
  [Parameter(Position = 0, ValueFromRemainingArguments = $true)]
  [string[]]$Game,
  [switch]$Apply,
  [switch]$NoPrompt,
  [switch]$WaitScript,
  [string]$GamesRoot  = 'C:\Games',
  [string]$Ludusavi   = 'C:\Tools\ludusavi\ludusavi.exe',
  [string]$BackupRoot = 'C:\GameSaves\ludusavi'
)

Add-Type -AssemblyName System.Web.Extensions
$json = New-Object System.Web.Script.Serialization.JavaScriptSerializer
$json.MaxJsonLength = [int]::MaxValue   # case-sensitive keys, unlike ConvertFrom-Json in PS 5.1

$stamp      = Get-Date -Format 'yyyyMMdd-HHmmss'
$retireDir  = Join-Path $HOME ("ludusavi-retired-shortcuts-" + (Get-Date -Format 'yyyyMMdd'))
$desktop    = [Environment]::GetFolderPath('Desktop')
$manifest   = Join-Path $BackupRoot 'vn-manifest.yaml'
$GamesRoot  = $GamesRoot.TrimEnd('\')
$waitScriptPath = Join-Path $PSScriptRoot 'ludusavi-wait-game.ps1'
$psExe      = Join-Path $env:SystemRoot 'System32\WindowsPowerShell\v1.0\powershell.exe'
$wrapRx     = '\bwrap\b.*?--name\s+"([^"]+)".*?\s--\s+"([^"]+)"'   # the same as sunshine-sync-apps.ps1's
$undo       = New-Object System.Collections.Generic.List[string]
$summary    = New-Object System.Collections.Generic.List[object]
$oldDirs    = @{}      # folder name -> where it was moved from in this run
$script:ManifestBackedUp = $false

# ---------- helpers ----------

function ConvertTo-Arg([string]$a) {
  # Windows argv quoting: double backslashes before a quote, escape the quote, wrap in quotes.
  $a = $a -replace '(\\*)"', '$1$1\"'
  $a = $a -replace '(\\+)$', '$1$1'
  '"' + $a + '"'
}

function Invoke-Ludusavi([string[]]$ArgList) {
  $psi = New-Object System.Diagnostics.ProcessStartInfo
  $psi.FileName = $Ludusavi
  $psi.Arguments = ($ArgList | ForEach-Object { ConvertTo-Arg $_ }) -join ' '
  $psi.UseShellExecute = $false
  $psi.RedirectStandardOutput = $true
  $psi.RedirectStandardError = $true
  $psi.StandardOutputEncoding = [Text.Encoding]::UTF8
  $psi.StandardErrorEncoding = [Text.Encoding]::UTF8
  $psi.CreateNoWindow = $true
  # Ignore a "Run this program as an administrator" compatibility flag on ludusavi.exe.
  $psi.EnvironmentVariables['__COMPAT_LAYER'] = 'RunAsInvoker'
  $p = [Diagnostics.Process]::Start($psi)
  $errTask = $p.StandardError.ReadToEndAsync()
  $out = $p.StandardOutput.ReadToEnd()
  $p.WaitForExit()
  [pscustomobject]@{ Out = $out; Err = $errTask.Result; Code = $p.ExitCode }
}

# Runs "<sub> --api <rest>" and returns the parsed JSON (a Dictionary), or $null.
function Invoke-LudusaviApi([string]$Sub, [string[]]$Rest) {
  $r = Invoke-Ludusavi (@($Sub, '--api') + $Rest)
  if (-not $r.Out.Trim()) { return $null }
  try { return $json.DeserializeObject($r.Out) } catch { return $null }
}

function Get-Games($data) {
  if ($data -and $data.ContainsKey('games') -and $data['games'] -is [System.Collections.IDictionary]) { return $data['games'] }
  return @{}
}

function Select-Option([string]$Question, [string[]]$Options) {
  if ($NoPrompt) { Write-Host "  $Question -> skipped (-NoPrompt)"; return $null }
  Write-Host "  $Question"
  for ($i = 0; $i -lt $Options.Count; $i++) { Write-Host ("    [{0}] {1}" -f ($i + 1), $Options[$i]) }
  Write-Host '    [s] skip this game'
  while ($true) {
    $a = Read-Host '  Choose'
    if ($a -eq 's') { return $null }
    $n = 0
    if ([int]::TryParse($a, [ref]$n) -and $n -ge 1 -and $n -le $Options.Count) { return $Options[$n - 1] }
  }
}

function Confirm-Step([string]$Question) {
  if ($NoPrompt) { Write-Host "  $Question -> no (-NoPrompt)"; return $false }
  (Read-Host "  $Question [y/N]") -match '^(y|yes)$'
}

# Runs one PowerShell command elevated (Windows shows a UAC prompt). Returns $false if declined.
function Invoke-Elevated([string]$Command) {
  $enc = [Convert]::ToBase64String([Text.Encoding]::Unicode.GetBytes($Command))
  try {
    Start-Process powershell -Verb RunAs -Wait -WindowStyle Hidden -ArgumentList "-NoProfile -EncodedCommand $enc" -ErrorAction Stop
    return $true
  } catch { return $false }
}

function ConvertTo-PsLiteral([string]$s) { "'" + ($s -replace "'", "''") + "'" }

$script:InstallDirIndex = $null
function Get-InstallDirIndex {
  if ($null -eq $script:InstallDirIndex) {
    Write-Host '  (loading the Ludusavi manifest once, a few seconds)'
    $idx = @{}   # PowerShell hashtables ignore case, like Windows folder names
    $r = Invoke-Ludusavi @('manifest', 'show', '--api')
    try { $m = $json.DeserializeObject($r.Out) } catch { $m = $null }
    if ($m) {
      foreach ($title in $m.Keys) {
        $e = $m[$title]
        if ($e -is [System.Collections.IDictionary] -and $e.ContainsKey('installDir') -and $e['installDir'] -is [System.Collections.IDictionary]) {
          foreach ($dir in $e['installDir'].Keys) {
            if (-not $idx.ContainsKey($dir)) { $idx[$dir] = New-Object System.Collections.Generic.List[string] }
            $idx[$dir].Add($title)
          }
        }
      }
    }
    $script:InstallDirIndex = $idx
  }
  $script:InstallDirIndex
}

function Resolve-Title([string]$Folder) {
  $exact = @((Get-Games (Invoke-LudusaviApi 'find' @($Folder))).Keys)
  if ($exact.Count -eq 1) { return @{ Title = $exact[0]; How = 'exact title' } }

  $idx = Get-InstallDirIndex
  if ($idx.ContainsKey($Folder)) {
    $t = @($idx[$Folder])
    if ($t.Count -eq 1) { return @{ Title = $t[0]; How = 'manifest installDir' } }
    $pick = Select-Option "Several manifest entries install to '$Folder':" $t
    if ($pick) { return @{ Title = $pick; How = 'manifest installDir (picked)' } }
    return $null
  }

  $norm = @((Get-Games (Invoke-LudusaviApi 'find' @('--normalized', $Folder))).Keys)
  if ($norm.Count -eq 1) { return @{ Title = $norm[0]; How = 'normalized title' } }
  if ($norm.Count -gt 1) {
    $pick = Select-Option "Several titles match '$Folder':" $norm
    if ($pick) { return @{ Title = $pick; How = 'normalized title (picked)' } }
    return $null
  }

  $fz = Get-Games (Invoke-LudusaviApi 'find' @('--fuzzy', $Folder))
  $top = @($fz.Keys | Sort-Object { $s = $fz[$_]['score']; if ($null -eq $s) { 0 } else { -[double]$s } } | Select-Object -First 6)
  if ($top.Count -gt 0) {
    $pick = Select-Option "No exact match for '$Folder'. Closest titles (pick one only if it's really this game; [s] lets you add it yourself):" $top
    if ($pick) { return @{ Title = $pick; How = 'fuzzy (picked)' } }
  }
  return $null
}

function Get-SaveDirs([string]$GameDir) {
  @(Get-ChildItem -LiteralPath $GameDir -Directory -Recurse -Depth 2 -ErrorAction SilentlyContinue |
    Where-Object { $_.Name -match '^(save|saves|savedata(_\w+)?|save_data|savegames?|userdata|mysav)$' } |
    ForEach-Object { $_.FullName.Substring($GameDir.TrimEnd('\').Length + 1) -replace '\\', '/' })
}

function ConvertTo-YamlKey([string]$s) { '"' + (($s -replace '\\', '\\') -replace '"', '\"') + '"' }

# Same shape as the existing entries in vn-manifest.yaml; one "files" key per save path.
function Format-ManifestEntry([string]$Title, [string[]]$Paths) {
  $t = ConvertTo-YamlKey $Title
  $lines = @("${t}:", "  installDir:", "    ${t}: {}", "  files:")
  foreach ($p in $Paths) {
    $lines += ("    " + (ConvertTo-YamlKey $p) + ":")
    $lines += "      tags:"
    $lines += "        - save"
  }
  ($lines -join "`n") + "`n"
}

# Manifest paths are globs: a literal [ or ] has to be written [[] or []].
function ConvertTo-GlobLiteral([string]$s) {
  -join ($s.ToCharArray() | ForEach-Object { if ($_ -eq '[') { '[[]' } elseif ($_ -eq ']') { '[]]' } else { [string]$_ } })
}

# C:\Users\alice\AppData\Roaming\Foo\Saves -> <winAppData>/Foo/Saves, C:\Games\X\savedata -> <base>/savedata, ...
# The placeholders resolve to the right folder on each laptop, so the entry works on both.
function ConvertTo-ManifestPath([string]$Path, [string]$GameDir) {
  $p = [IO.Path]::GetFullPath($Path).TrimEnd('\')
  $map = @(   # most specific first: Documents can sit under the home folder (OneDrive), and so on
    @($GameDir, '<base>'),
    @((Join-Path $env:USERPROFILE 'AppData\LocalLow'), '<home>/AppData/LocalLow'),
    @([Environment]::GetFolderPath('LocalApplicationData'), '<winLocalAppData>'),
    @([Environment]::GetFolderPath('ApplicationData'), '<winAppData>'),
    @([Environment]::GetFolderPath('MyDocuments'), '<winDocuments>'),
    @($env:PUBLIC, '<winPublic>'),
    @($env:ProgramData, '<winProgramData>'),
    @($env:windir, '<winDir>'),
    @($env:USERPROFILE, '<home>')
  )
  foreach ($m in $map) {
    $d = $m[0]; if (-not $d) { continue }
    $d = $d.TrimEnd('\')
    if ($p -ieq $d) { return $m[1] }
    if (Test-Under $p $d) { return $m[1] + '/' + (ConvertTo-GlobLiteral ($p.Substring($d.Length + 1) -replace '\\', '/')) }
  }
  ConvertTo-GlobLiteral ($p -replace '\\', '/')
}

# Asks for one or more save paths (dragged or typed) and returns them as manifest paths.
function Read-SavePaths([string]$GameDir) {
  $paths = New-Object System.Collections.Generic.List[string]
  Write-Host "  Where does it keep its saves? Drag the save folder (or file) into this window, or type its path,"
  Write-Host "  then Enter. %APPDATA% and the like work, and a path without a drive letter means inside the game folder."
  Write-Host "  Not sure? PCGamingWiki's 'Game data' section for the game lists it."
  while ($true) {
    $q = if ($paths.Count) { '  Another save path (or just Enter when done)' } else { '  Save path' }
    $a = (Read-Host $q).Trim().Trim('"').Trim()
    if (-not $a) { break }
    $a = [Environment]::ExpandEnvironmentVariables($a)
    if (-not [IO.Path]::IsPathRooted($a)) { $a = Join-Path $GameDir $a }
    try { $a = [IO.Path]::GetFullPath($a).TrimEnd('\') } catch { Write-Warning "  Not a valid path: $a"; continue }
    if ($a -ieq $GameDir.TrimEnd('\')) { Write-Warning "  That's the whole game folder. Give the save folder inside it."; continue }
    if (Test-Path -LiteralPath $a -PathType Container) {
      $bytes = (Get-ChildItem -LiteralPath $a -Recurse -File -ErrorAction SilentlyContinue | Measure-Object Length -Sum).Sum
      if ($bytes -gt 500MB -and -not (Confirm-Step ("$a holds {0:N1} GB, a lot for saves. Use it anyway?" -f ($bytes / 1GB)))) { continue }
    } elseif (-not (Test-Path -LiteralPath $a)) {
      if (-not (Confirm-Step "$a doesn't exist (yet). Add it anyway?")) { continue }
    }
    $mp = ConvertTo-ManifestPath $a $GameDir
    if ($mp -notmatch '^<') { Write-Warning "  It's outside the game folder and your user folders, so it's kept as a fixed path: the other laptop needs the same one." }
    Write-Host "    -> $mp"
    $paths.Add($mp)
  }
  $paths.ToArray()
}

# Asks where the saves are and adds the game to vn-manifest.yaml. Returns $true once Ludusavi knows it.
function Add-ManifestEntry([string]$Folder, [string]$GameDir) {
  $cand = @(Get-SaveDirs $GameDir | ForEach-Object { Join-Path $GameDir ($_ -replace '/', '\') })
  Write-Host "  Ludusavi doesn't know this game."
  if (-not $Apply) {
    Write-Host "  With -Apply it asks where the saves are and adds the game to vn-manifest.yaml."
    if ($cand.Count) { Write-Host ("  Save-like folders in the game folder: " + ($cand -join ', ')) }
    return $false
  }
  if ($NoPrompt) { Write-Host "  Skipped (-NoPrompt): it needs the save path from you."; return $false }

  $paths = @()
  if ($cand.Count) {
    $other = 'Somewhere else (drag or type the path)'
    $pick = Select-Option "Where are its saves? Found in the game folder:" (@($cand) + $other)
    if (-not $pick) { return $false }
    if ($pick -ne $other) { $paths = @(ConvertTo-ManifestPath $pick $GameDir) }
  } else {
    Write-Host "  (Never played it, and no idea where it saves? Play once, save, quit, then run this again.)"
  }
  if ($paths.Count -eq 0) { $paths = @(Read-SavePaths $GameDir) }
  if ($paths.Count -eq 0) { Write-Host "  No save path given: skipped."; return $false }

  $entry = Format-ManifestEntry $Folder $paths
  Write-Host "  Entry for ${manifest}:"
  Write-Host ($entry -replace '(?m)^(?=.)', '    ')
  if (-not (Confirm-Step "Add it?")) { return $false }

  if (-not $script:ManifestBackedUp) {
    $bak = Join-Path $HOME "vn-manifest.yaml.bak-$stamp"
    Copy-Item -LiteralPath $manifest -Destination $bak
    $undo.Add("Copy-Item -LiteralPath '$bak' -Destination '$manifest'   # vn-manifest.yaml as before this run")
    $script:ManifestBackedUp = $true
  }
  $text = [IO.File]::ReadAllText($manifest)
  $sep = if ($text.Length -gt 0 -and -not $text.EndsWith("`n")) { "`n" } else { '' }
  [IO.File]::AppendAllText($manifest, $sep + $entry, (New-Object Text.UTF8Encoding $false))
  Write-Host "  Added to $manifest (it syncs to the other laptop)."

  $check = @((Get-Games (Invoke-LudusaviApi 'find' @($Folder))).Keys)
  if ($check.Count -ne 1) {
    Write-Warning "  Ludusavi still doesn't find '$Folder'. Check manifest.secondary in %APPDATA%\ludusavi\config.yaml."
    return $false
  }
  return $true
}

# What a wrapped shortcut runs, from its Arguments and Start in folder. Three forms, all
# "wrap --name "<Title>" ... -- <command>":
#   plain:        -- "<exe>"                                                          (addgame's)
#   wait script:  -- "...\powershell.exe" ... -File "...\ludusavi-wait-game.ps1" "<exe>" -Title ...  (RimWorld)
#   own script:   -- "...\powershell.exe" ... -File "<script>.ps1" ... -GameDir "<dir>"            (Tsukihime; no exe)
# Returns Title, Exe (the game's, or $null for its own script) and Dir (the exe's folder, else -GameDir,
# else Start in), or $null when the arguments aren't a wrap. The same function is in all three scripts.
function Get-WrapInfo([string]$Arguments, [string]$WorkDir) {
  if ($Arguments -notmatch $wrapRx) { return $null }
  $title = $Matches[1]; $exe = $Matches[2]; $dir = $null
  if ([IO.Path]::GetFileName($exe) -match '^(powershell|pwsh)\.exe$') {
    if ($Arguments -match '\\ludusavi-wait-game\.ps1"?\s+(?:"([^"]+)"|([^\s"-]\S*))') { $exe = "$($Matches[1])$($Matches[2])" }
    else {
      $exe = $null
      if ($Arguments -match '-GameDir\s+(?:"([^"]+)"|(\S+))') { $dir = "$($Matches[1])$($Matches[2])" } elseif ($WorkDir) { $dir = $WorkDir }
    }
  }
  if ($exe) { $dir = Split-Path $exe }
  [pscustomobject]@{ Title = $title; Exe = $exe; Dir = $dir }
}

function Get-AllShortcuts {
  $sh = New-Object -ComObject WScript.Shell
  $dirs = @(
    [Environment]::GetFolderPath('Desktop'),
    [Environment]::GetFolderPath('CommonDesktopDirectory'),
    [Environment]::GetFolderPath('Programs'),
    [Environment]::GetFolderPath('CommonPrograms'),
    (Join-Path $env:APPDATA 'Microsoft\Internet Explorer\Quick Launch\User Pinned\TaskBar')
  ) | Where-Object { $_ -and (Test-Path -LiteralPath $_) } | Select-Object -Unique
  foreach ($d in $dirs) {
    Get-ChildItem -LiteralPath $d -Recurse -Filter *.lnk -ErrorAction SilentlyContinue | ForEach-Object {
      try {
        $s = $sh.CreateShortcut($_.FullName)
        [pscustomobject]@{ Path = $_.FullName; Target = $s.TargetPath; Args = $s.Arguments; WorkDir = $s.WorkingDirectory }
      } catch { }
    }
  }
}

function Test-Under([string]$Path, [string]$Dir) {
  if (-not $Path -or -not $Dir) { return $false }
  $Path.StartsWith($Dir.TrimEnd('\') + '\', [StringComparison]::OrdinalIgnoreCase)
}

$notGameExe = '^(unins\d*|uninstall.*|UnityCrashHandler(32|64)?|.*crash.*|.*setup.*|.*redist.*|vc_?redist.*|dxwebsetup|UE4PrereqSetup.*|notification_helper|.*updater.*)\.exe$'

function Find-GameExe([string]$GameDir, $Unwrapped, [string]$OldDir) {
  # Shortcut targets, with targets in the folder's old location mapped to the new one.
  $fromLnk = @($Unwrapped | ForEach-Object {
      $t = $_.Target
      if ($OldDir -and (Test-Under $t $OldDir)) { $t = $GameDir.TrimEnd('\') + $t.Substring($OldDir.TrimEnd('\').Length) }
      $t
    } | Where-Object { $_ -like '*.exe' -and (Test-Under $_ $GameDir) -and (Test-Path -LiteralPath $_) } | Select-Object -Unique)
  if ($fromLnk.Count -eq 1) { return @{ Exe = $fromLnk[0]; How = 'from an existing shortcut' } }

  if ($fromLnk.Count -gt 1) { $c = @($fromLnk | ForEach-Object { Get-Item -LiteralPath $_ }) }
  else {
    $c = @(Get-ChildItem -LiteralPath $GameDir -Filter *.exe -File -ErrorAction SilentlyContinue | Where-Object { $_.Name -notmatch $notGameExe })
    if ($c.Count -eq 0) {
      $c = @(Get-ChildItem -LiteralPath $GameDir -Filter *.exe -File -Recurse -Depth 2 -ErrorAction SilentlyContinue | Where-Object { $_.Name -notmatch $notGameExe })
    }
  }
  if ($c.Count -eq 1) { return @{ Exe = $c[0].FullName; How = 'only exe in the folder' } }
  if ($c.Count -eq 0) { return $null }
  $pick = Select-Option "Which exe starts the game?" @($c | ForEach-Object { $_.FullName })
  if ($pick) { return @{ Exe = $pick; How = 'picked' } }
  return $null
}

# Turns what was passed as -Game (names, paths, dragged folders) into folder names under C:\Games.
function Resolve-GameArgs([string[]]$Items) {
  $names = New-Object System.Collections.Generic.List[string]
  foreach ($g in $Items) {
    $g = $g.Trim().Trim('"').TrimEnd('\')
    if (-not $g) { continue }
    if (-not [IO.Path]::IsPathRooted($g) -and (Test-Path -LiteralPath (Join-Path $GamesRoot $g) -PathType Container)) { $names.Add($g); continue }
    if (-not (Test-Path -LiteralPath $g -PathType Container)) { Write-Warning "No such game folder: $g (looked in $GamesRoot too)"; continue }

    $full = (Get-Item -LiteralPath $g).FullName.TrimEnd('\')
    $leaf = Split-Path $full -Leaf
    if ((Split-Path $full -Parent).TrimEnd('\') -ieq $GamesRoot) { $names.Add($leaf); continue }

    Write-Host ""
    Write-Host "$full is outside $GamesRoot. Games go in $GamesRoot\<name>, the same path on both laptops."
    if (-not $Apply) { Write-Host "  Would offer to move it there (with -Apply). Skipped in this dry run."; continue }
    $name = $leaf
    if (-not $NoPrompt) {
      $a = (Read-Host "  Name for it in $GamesRoot (Enter keeps '$leaf')").Trim()
      if ($a) { $name = $a }
    }
    $dest = Join-Path $GamesRoot $name
    if (Test-Path -LiteralPath $dest) { Write-Warning "  $dest already exists: move or rename by hand."; continue }
    if ([IO.Path]::GetPathRoot($full) -ine [IO.Path]::GetPathRoot($GamesRoot)) {
      Write-Warning "  $full is on another drive. Move it to $dest yourself (move, don't copy), then run this again."; continue
    }
    if (-not (Confirm-Step "Move $full to ${dest}?")) { continue }
    try { Move-Item -LiteralPath $full -Destination $dest -ErrorAction Stop }
    catch { Write-Warning "  Move failed: $($_.Exception.Message.Trim()) (is the game running?)"; continue }
    Write-Host "  Moved to $dest"
    $undo.Add("Move-Item -LiteralPath '$dest' -Destination '$full'")
    $oldDirs[$name] = $full
    $names.Add($name)
  }
  , $names
}

# ---------- start ----------

$outDir = Join-Path $HOME 'paste-out'
New-Item -ItemType Directory -Force -Path $outDir | Out-Null
$log = Join-Path $outDir "ludusavi-setup-$stamp.txt"
Start-Transcript -Path $log | Out-Null
try {
  Write-Host ("Mode: " + $(if ($Apply) { 'APPLY (makes changes)' } else { 'dry run (no changes; add -Apply to make them)' }))
  foreach ($p in @($Ludusavi, $GamesRoot, $BackupRoot)) {
    if (-not (Test-Path -LiteralPath $p)) { throw "Missing: $p" }
  }
  $cfg = Join-Path $env:APPDATA 'ludusavi\config.yaml'
  if (-not (Test-Path -LiteralPath $cfg) -or -not (Select-String -LiteralPath $cfg -Pattern 'GameSaves[\\/]+ludusavi' -Quiet)) {
    Write-Warning "Ludusavi's config.yaml doesn't mention GameSaves/ludusavi: check backup.path and restore.path before -Apply."
  }

  $folders = @(Get-ChildItem -LiteralPath $GamesRoot -Directory | Sort-Object Name)
  if ($Game) {
    $names = Resolve-GameArgs $Game
    $folders = @(Get-ChildItem -LiteralPath $GamesRoot -Directory | Where-Object { $names -contains $_.Name } | Sort-Object Name)
  }

  $shortcuts = @(Get-AllShortcuts)
  $wrappedAll = @($shortcuts | Where-Object { $_.Target -and ([IO.Path]::GetFileName($_.Target) -ieq 'ludusavi.exe') })

  foreach ($f in $folders) {
    $folder = $f.Name; $dir = $f.FullName
    $oldDir = if ($oldDirs.ContainsKey($folder)) { $oldDirs[$folder] } else { $null }
    Write-Host ""
    Write-Host "=== $folder ==="
    $row = [ordered]@{ Folder = $folder; Title = ''; Saves = ''; Backups = ''; Status = '' }

    # 1. Already wrapped?
    $mine = @($wrappedAll | Where-Object {
        ($_.Args -match ('--\s+"?' + [regex]::Escape($dir.TrimEnd('\')) + '\\')) -or
        (($w = Get-WrapInfo $_.Args $_.WorkDir) -and $w.Dir -and (($w.Dir.TrimEnd('\') -ieq $dir.TrimEnd('\')) -or (Test-Under $w.Dir $dir))) })
    $unwrapped = @($shortcuts | Where-Object {
        $_.Target -and -not ([IO.Path]::GetFileName($_.Target) -ieq 'ludusavi.exe') -and ((Test-Under $_.Target $dir) -or (Test-Under $_.Target $oldDir)) })

    # 2. Title
    $tm = $null
    if ($mine.Count -ge 1 -and $mine[0].Args -match '--name\s+"([^"]+)"') { $tm = @{ Title = $Matches[1]; How = 'from the wrapped shortcut' } }
    else { $tm = Resolve-Title $folder }
    if (-not $tm) {
      if (Add-ManifestEntry $folder $dir) { $tm = @{ Title = $folder; How = 'added to vn-manifest.yaml' } }
      else {
        $row.Status = 'needs a vn-manifest entry'; $summary.Add([pscustomobject]$row); continue
      }
    }
    $title = $tm.Title; $row.Title = $title
    Write-Host "  Title:    $title ($($tm.How))"

    # 3. Saves and backups
    $pv = Get-Games (Invoke-LudusaviApi 'backup' @('--preview', $title))
    $files = 0; $reg = 0; $change = ''
    if ($pv.ContainsKey($title)) {
      $e = $pv[$title]; $change = $e['change']
      if ($e['files'] -is [System.Collections.IDictionary]) { $files = @($e['files'].Keys | Where-Object { -not $e['files'][$_]['ignored'] }).Count }
      if ($e['registry'] -is [System.Collections.IDictionary]) { $reg = $e['registry'].Count }
    }
    $bk = Get-Games (Invoke-LudusaviApi 'backups' @($title))
    $backups = @()
    if ($bk.ContainsKey($title) -and $bk[$title]['backups']) { $backups = @($bk[$title]['backups'] | Sort-Object { [datetime]$_['when'] }) }
    $newest = if ($backups.Count) { $backups[-1] } else { $null }
    $row.Saves = "$files files" + $(if ($reg) { " + $reg reg" } else { '' })
    $row.Backups = "$($backups.Count)"
    Write-Host ("  Saves:    $files files" + $(if ($reg) { ", $reg registry keys" } else { '' }) + $(if ($change) { " (vs newest backup: $change)" } else { '' }))
    Write-Host ("  Backups:  $($backups.Count)" + $(if ($newest) { ", newest $($newest['name']) at $($newest['when'])" } else { '' }))

    if ($mine.Count -ge 1) {
      Write-Host "  Already set up: $($mine[0].Path)"
      if ($backups.Count -eq 0 -and $files -eq 0) { Write-Host "  Still no backup. If you've played it from that shortcut, Ludusavi isn't finding its saves." }
      foreach ($u in $unwrapped) { Write-Warning "  Unwrapped shortcut still points to this game: $($u.Path)" }
      $row.Status = 'already set up'; $summary.Add([pscustomobject]$row); continue
    }

    # 4. Exe
    $em = Find-GameExe $dir $unwrapped $oldDir
    if (-not $em) { Write-Host "  No game exe found: skipped."; $row.Status = 'no exe'; $summary.Add([pscustomobject]$row); continue }
    $exe = $em.Exe
    Write-Host "  Exe:      $exe ($($em.How))"
    $exeName = [IO.Path]::GetFileName($exe)
    $elsewhere = @($shortcuts | Where-Object {
        $_.Target -and ([IO.Path]::GetFileName($_.Target) -ieq $exeName) -and -not (Test-Under $_.Target $GamesRoot) -and -not (Test-Under $_.Target $oldDir) })
    foreach ($o in $elsewhere) { Write-Warning "  A shortcut starts an exe with the same name outside $GamesRoot (an old copy of this game? if so, retire it): $($o.Path) -> $($o.Target)" }

    # Plan
    $doBackup = $false
    if ($files -eq 0 -and $backups.Count -eq 0) {
      Write-Host "  No saves and no backups yet: the shortcut is still made. Its first launch says there's no backup to restore, which is expected."
      Write-Host "  If you HAVE played it on this laptop, Ludusavi isn't finding its saves: check with a backup preview after playing."
    } elseif ($files -gt 0 -and $backups.Count -eq 0) {
      $doBackup = $true
      Write-Host "  First backup: yes (saves exist, no backup yet)."
    } elseif ($files -gt 0 -and $change -ne 'Same') {
      Write-Warning "  Live saves differ from the newest backup (likely the other laptop's). No backup made: the first wrapped launch restores the newest backup, and asks first if a live file is newer."
    } else {
      Write-Host "  Backups exist: the first wrapped launch restores the newest one."
    }

    $lnkName = ($title -replace '[\\/:*?"<>|]', '') + '.lnk'
    $lnkPath = Join-Path $desktop $lnkName
    $qTitle = '"' + ($title -replace '"', '\"') + '"'
    if ($WaitScript) {
      if (-not (Test-Path -LiteralPath $waitScriptPath)) { Write-Warning "  -WaitScript: $waitScriptPath isn't here, so no shortcut. Copy it next to this script."; $row.Status = 'no wait script'; $summary.Add([pscustomobject]$row); continue }
      $lnkArgs = "wrap --name $qTitle --force --ask-downgrade --no-backup --gui -- `"$psExe`" -NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File `"$waitScriptPath`" `"$exe`" -Title $qTitle"
    } else {
      $lnkArgs = "wrap --name $qTitle --force --ask-downgrade --gui -- `"$exe`""
    }
    foreach ($u in $unwrapped) { Write-Host "  Retire:   $($u.Path) -> $retireDir" }
    Write-Host "  Create:   $lnkPath"
    Write-Host "            $Ludusavi $lnkArgs"

    if (-not $Apply) { $row.Status = 'would set up'; $summary.Add([pscustomobject]$row); continue }

    # 5. Apply
    foreach ($u in $unwrapped) {
      New-Item -ItemType Directory -Force -Path $retireDir | Out-Null
      $dest = Join-Path $retireDir ([IO.Path]::GetFileName($u.Path))
      if (Test-Path -LiteralPath $dest) { $dest = Join-Path $retireDir ("$stamp-" + [IO.Path]::GetFileName($u.Path)) }
      $moved = $false; $elevated = $false
      try { Move-Item -LiteralPath $u.Path -Destination $dest -ErrorAction Stop; $moved = $true }
      catch {
        if (-not $NoPrompt) {
          Write-Host "  $($u.Path) needs admin to move: approve the Windows prompt."
          $null = Invoke-Elevated ("Move-Item -LiteralPath " + (ConvertTo-PsLiteral $u.Path) + " -Destination " + (ConvertTo-PsLiteral $dest))
          $moved = (Test-Path -LiteralPath $dest) -and -not (Test-Path -LiteralPath $u.Path); $elevated = $true
        }
      }
      if ($moved) {
        Write-Host "  Retired:  $($u.Path)"
        $undo.Add("Move-Item -LiteralPath '$dest' -Destination '$($u.Path)'" + $(if ($elevated) { '   # needs an admin PowerShell' } else { '' }))
      } else {
        Write-Warning "  Couldn't move $($u.Path). Delete it by hand."
      }
    }
    if ($doBackup) {
      $isNew = -not (Test-Path -LiteralPath (Join-Path $BackupRoot $title))
      $r = Invoke-Ludusavi @('backup', '--force', $title)
      Write-Host ($r.Out.Trim() -replace '(?m)^', '    ')
      if ($r.Code -ne 0) { Write-Warning "  Backup failed (exit $($r.Code)): $($r.Err.Trim()). No shortcut made."; $row.Status = 'backup failed'; $summary.Add([pscustomobject]$row); continue }
      if ($isNew) { $undo.Add("Remove-Item -LiteralPath '" + (Join-Path $BackupRoot $title) + "' -Recurse   # the first backup") }
    }
    if (Test-Path -LiteralPath $lnkPath) {
      Write-Warning "  $lnkPath already exists and isn't a wrapped shortcut for this folder: not overwritten."
      $row.Status = 'shortcut name taken'; $summary.Add([pscustomobject]$row); continue
    }
    $sh = New-Object -ComObject WScript.Shell
    $s = $sh.CreateShortcut($lnkPath)
    $s.TargetPath = $Ludusavi
    $s.Arguments = $lnkArgs
    $s.WorkingDirectory = [IO.Path]::GetDirectoryName($exe)
    $s.IconLocation = "$exe,0"
    $s.Save()
    Write-Host "  Created:  $lnkPath"
    $undo.Add("Remove-Item -LiteralPath '$lnkPath'")
    $row.Status = 'set up'; $summary.Add([pscustomobject]$row)
  }

  Write-Host ""
  Write-Host "=== Summary ==="
  if ($summary.Count) { $summary | Format-Table -AutoSize | Out-String -Width 200 | Write-Host } else { Write-Host "Nothing to do." }
  if ($undo.Count) {
    Write-Host "Undo (run in this order):"
    for ($i = $undo.Count - 1; $i -ge 0; $i--) { Write-Host "  $($undo[$i])" }
  }
  if ($Apply -and ($summary | Where-Object { $_.Status -eq 'set up' })) {
    Write-Host "Next: start the game from its new Desktop shortcut, play, quit, and check that $BackupRoot\<Title>\ gets a backup."
  }
} finally {
  Stop-Transcript | Out-Null
  Write-Host "Log: $log"
}
