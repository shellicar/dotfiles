# Tests setup/windows/setup.ps1. Run it in both Windows PowerShell 5.1 and 7.
# The home folder is a temporary one, and winget, gpg and the user's environment
# variables are stand-ins, so nothing on this machine is changed.

$repo = Split-Path (Split-Path $PSScriptRoot)
. "$repo\setup\windows\setup.ps1"

$realHome = $env:USERPROFILE
$realLocal = $env:LOCALAPPDATA
$major = ((Get-Content "$repo\setup\versions") -match '^PNPM_MAJOR=' -replace 'PNPM_MAJOR=', '').Trim()
$script:Passed = 0
$script:Bad = 0
function Check([string]$What, [bool]$Ok) {
  if ($Ok) { $script:Passed++ } else { $script:Bad++; Write-Output "FAIL: $What" }
}

function winget { $script:WingetArgs = $args; $global:LASTEXITCODE = $script:WingetExit }
function FakeGpg {
  $global:LASTEXITCODE = 0
  if ($args -contains '--list-keys') { if (-not $script:HasKey) { $global:LASTEXITCODE = 2 } }
  elseif ($args -contains '--export-ownertrust') { $script:Trust }
  elseif ($args -contains '--import-ownertrust') { $script:Trust += [IO.File]::ReadAllText($args[-1]).Trim() }
}
$Gpg = 'FakeGpg'
function Get-UserVariable([string]$Name) { $script:Vars[$Name] }
function Set-UserVariable([string]$Name, [string]$Value) { $script:Vars[$Name] = $Value; $script:Writes++ }
# The installer stand-in puts pnpm where pnpm setup would, at the major asked for.
function Save-PnpmInstaller([string]$File) { [IO.File]::WriteAllText($File, 'installer') }
function Invoke-PnpmInstaller([string]$File, [string]$Major) {
  $script:Installs += $Major
  $global:LASTEXITCODE = $script:InstallerExit
  if ($script:InstallerExit -ne 0) { return }
  New-Item -ItemType Directory "$env:LOCALAPPDATA\pnpm\bin" -Force | Out-Null
  [IO.File]::WriteAllText("$env:LOCALAPPDATA\pnpm\bin\pnpm.exe", "$Major.0.0")
}
function Get-PnpmVersion([string]$Exe) { [IO.File]::ReadAllText($Exe) }
function Get-ProfilePath { "$env:USERPROFILE\Documents\PowerShell\profile.ps1" }

function Reset-Machine {
  $script:WingetExit = 0; $script:HasKey = $true; $script:Trust = @(); $script:Vars = @{}; $script:Writes = 0
  $script:Installs = @(); $script:InstallerExit = 0
  $env:USERPROFILE = Join-Path $tmp ([guid]::NewGuid())
  $env:LOCALAPPDATA = "$env:USERPROFILE\AppData\Local"
  New-Item -ItemType Directory "$env:USERPROFILE\dotfiles\home" -Force | Out-Null
  Copy-Item "$repo\home\windows" "$env:USERPROFILE\dotfiles\home\windows" -Recurse
}
function Read-Home([string]$Name) { [IO.File]::ReadAllText("$env:USERPROFILE\$Name") }

$tmp = Join-Path ([IO.Path]::GetTempPath()) "dotfiles-test-$([guid]::NewGuid())"
try {
  # A new machine.
  Reset-Machine
  Invoke-Setup 6>$null
  Check 'a new machine: no step fails' (-not $script:Failed)
  Check 'a new machine: winget gets the package list' ($script:WingetArgs -contains "$repo\setup\windows\packages.json")
  Check 'a new machine: the git config loads dotfiles' ((Read-Home '.gitconfig') -match '(?m)^\tpath = ~/dotfiles/home/windows/\.gitconfig$')
  Check 'a new machine: the psmux config loads dotfiles' ((Read-Home '.psmux.conf') -match '(?m)^source-file ~/dotfiles/home/windows/\.psmux\.conf$')
  Check 'the files have no BOM' ([IO.File]::ReadAllBytes("$env:USERPROFILE\.gitconfig")[0] -eq [byte][char]';')
  Check 'the key is trusted' ("$($script:Trust)" -eq 'B92C14F32704628ADC98CA92A9B6327CEDF47732:6:')
  Check 'uv uses only its own Pythons' ($script:Vars['UV_PYTHON_PREFERENCE'] -eq 'only-managed')
  Check 'uv puts no Python on PATH or in the registry' ($script:Vars['UV_PYTHON_INSTALL_BIN'] -eq '0' -and $script:Vars['UV_PYTHON_INSTALL_REGISTRY'] -eq '0')
  Check "a new machine: PowerShell 7's profile loads dotfiles, its folder made" ((Test-Path (Get-ProfilePath)) -and (Read-Home 'Documents\PowerShell\profile.ps1') -match '(?m)^\. ~/dotfiles/home/windows/profile\.ps1$')
  Check "pnpm's installer is run once, at the major in setup/versions" ($major -match '^\d+$' -and "$($script:Installs)" -eq $major)

  # Again, after a machine-only setting was added.
  Add-Content "$env:USERPROFILE\.gitconfig" "`n[safe]`n`tdirectory = C:/x"
  $before = Read-Home '.gitconfig'
  $writes = $script:Writes
  Invoke-Setup 6>$null
  Check 'a second run: no step fails' (-not $script:Failed)
  Check 'a second run: a machine-only setting is kept' ((Read-Home '.gitconfig') -ceq $before)
  Check 'a second run: nothing is backed up' (-not (Test-Path "$env:USERPROFILE\*.pre-dotfiles"))
  Check 'a second run: trust and variables are not written again' ($script:Trust.Count -eq 1 -and $script:Writes -eq $writes)
  Check 'a second run: pnpm at the major is not installed again' ($script:Installs.Count -eq 1)

  # pnpm at an older major, where pnpm setup used to put it.
  Reset-Machine
  New-Item -ItemType Directory "$env:LOCALAPPDATA\pnpm" -Force | Out-Null
  [IO.File]::WriteAllText("$env:LOCALAPPDATA\pnpm\pnpm.exe", '10.4.1')
  Invoke-Setup 6>$null
  Check 'pnpm at another major is installed at the right one' ("$($script:Installs)" -eq $major)

  # pnpm's installer failing.
  Reset-Machine
  $script:InstallerExit = 1
  Invoke-Setup 6>$null
  Check "pnpm's installer failing fails only that step" ("$($script:Failed)" -eq 'pnpm')

  # A machine with configs of its own.
  Reset-Machine
  [IO.File]::WriteAllText("$env:USERPROFILE\.gitconfig", "; ~/dotfiles/home/windows/.gitconfig`n[user]`n`tname = Own`n")
  Invoke-Setup 6>$null
  Check 'an existing config is backed up, a comment naming dotfiles or not' ((Read-Home '.gitconfig.pre-dotfiles') -match 'name = Own')
  Check 'an existing config is replaced' ((Read-Home '.gitconfig') -match 'path = ~/dotfiles')

  # A profile of its own.
  Reset-Machine
  New-Item -ItemType Directory "$env:USERPROFILE\Documents\PowerShell" | Out-Null
  [IO.File]::WriteAllText((Get-ProfilePath), "Set-Alias g git`n")
  Invoke-Setup 6>$null
  Check 'an existing profile is backed up beside it' ((Test-Path "$(Get-ProfilePath).pre-dotfiles") -and (Read-Home 'Documents\PowerShell\profile.ps1.pre-dotfiles') -match 'Set-Alias g git')
  Check 'an existing profile is replaced' ((Read-Home 'Documents\PowerShell\profile.ps1') -match '~/dotfiles/home/windows/profile\.ps1')

  # The repo's profile, loaded for real, with fnm a stand-in.
  $fnmBin = Join-Path $tmp 'fnm-bin'
  New-Item -ItemType Directory $fnmBin -Force | Out-Null
  [IO.File]::WriteAllText("$fnmBin\fnm.cmd", "@echo `$env:FnmArgs = '%*'`n")
  $loaded = pwsh -NoProfile -Command "`$env:PATH = '$fnmBin;' + `$env:PATH; . '$repo\home\windows\profile.ps1'; `$env:FnmArgs"
  Check "the profile loads fnm's env for PowerShell, following .node-version" ("$loaded".Trim() -eq 'env --use-on-cd --shell powershell')
  $loaded = pwsh -NoProfile -Command "`$env:PATH = 'C:\nowhere'; . '$repo\home\windows\profile.ps1'; 'ok'"
  Check 'the profile loads without fnm' ("$loaded".Trim() -eq 'ok')

  # A config and a backup both there.
  Reset-Machine
  [IO.File]::WriteAllText("$env:USERPROFILE\.gitconfig", 'current')
  [IO.File]::WriteAllText("$env:USERPROFILE\.gitconfig.pre-dotfiles", 'older')
  Invoke-Setup 6>$null
  Check 'a backup in the way fails only that step' ("$($script:Failed)" -eq 'git config')
  Check 'a backup in the way: both files are kept' ((Read-Home '.gitconfig') -eq 'current' -and (Read-Home '.gitconfig.pre-dotfiles') -eq 'older')
  Check 'a backup in the way: later steps still run' ((Test-Path "$env:USERPROFILE\.psmux.conf") -and $script:Vars.Count -eq 3)

  # Failures outside the script.
  Reset-Machine
  $script:WingetExit = 5; $script:HasKey = $false
  Invoke-Setup 6>$null
  Check 'winget failing and a missing key are both named' (($script:Failed -join ',') -eq 'winget packages,GPG key trust')
  Check 'a missing key is not trusted' ($script:Trust.Count -eq 0)

  # Cloned somewhere else.
  Reset-Machine
  Remove-Item "$env:USERPROFILE\dotfiles" -Recurse
  Invoke-Setup 6>$null
  Check 'no ~/dotfiles: no config is written that loads nothing' (-not (Test-Path "$env:USERPROFILE\.gitconfig"))
} finally {
  $env:USERPROFILE = $realHome
  $env:LOCALAPPDATA = $realLocal
  if (Test-Path $tmp) { Remove-Item $tmp -Recurse -Force }
}

if ($script:Bad) { Write-Output "tests: $($script:Bad) of $($script:Bad + $script:Passed) FAILED"; exit 1 }
Write-Output "tests: $($script:Passed) passed"
exit 0
