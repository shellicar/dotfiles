# Windows bootstrap: winget packages -> configs and PowerShell 7's profile ->
# GPG trust -> uv's settings -> pnpm.
# Each step runs even when one before it failed, and the script exits 1 naming
# the ones that did, as setup/steps.sh does. Safe to run again.
#
# Works in Windows PowerShell 5.1, the only one on a new machine. ASCII only:
# 5.1 reads a file with no BOM in the system's ANSI code page.
#
# Dot-sourcing this defines the functions and runs nothing, for tests/windows/.

$Dotfiles = Split-Path (Split-Path $PSScriptRoot)
$Gpg = "$env:ProgramFiles\GnuPG\bin\gpg.exe"

# A step stops at its first throw. A native command's failure doesn't throw, so
# each is followed by a look at its exit code.
$script:Failed = @()
function Invoke-Step([string]$Name, [scriptblock]$Body) {
  Write-Host "==> $Name" -ForegroundColor Cyan
  try { & $Body } catch {
    Write-Host "  FAILED: $($_.Exception.Message)" -ForegroundColor Red
    $script:Failed += $Name
  }
}

function Install-Packages {
  winget import -i "$PSScriptRoot\packages.json" --no-upgrade --accept-package-agreements --accept-source-agreements --disable-interactivity
  if ($LASTEXITCODE -ne 0) { throw "winget import exited with $LASTEXITCODE" }
}

# Writes a file in the home folder that loads its dotfiles version. A file that
# loads it already is left alone, with whatever else it holds.
# $Path, when given, is where the file goes instead.
function Install-Loader([string]$Name, [string]$Content, [string]$Path) {
  $shown = $Path
  if (-not $Path) { $Path = Join-Path $env:USERPROFILE $Name; $shown = "~/$Name" }
  $backup = "$Path.pre-dotfiles"
  $source = "~/dotfiles/home/windows/$Name"
  if (-not (Test-Path -LiteralPath (Join-Path $env:USERPROFILE "dotfiles\home\windows\$Name"))) {
    throw "$source not found: the repo has to be cloned to ~/dotfiles"
  }
  if (Test-Path -LiteralPath $Path) {
    $loads = '^\s*[^#;\s].*' + [regex]::Escape($source) + '\s*$'
    if (Select-String -LiteralPath $Path -Pattern $loads -Quiet) {
      Write-Host "  $shown already loads $source"
      return
    }
    if (Test-Path -LiteralPath $backup) {
      throw "$shown and $shown.pre-dotfiles are both there: move one of them aside"
    }
    Move-Item -LiteralPath $Path -Destination $backup -ErrorAction Stop
    Write-Host "  $shown moved to $shown.pre-dotfiles: copy back anything only this machine needs"
  }
  New-Item -ItemType Directory (Split-Path $Path) -Force | Out-Null
  # Not Set-Content, whose UTF-8 starts with a BOM in 5.1.
  [IO.File]::WriteAllText($Path, $Content.Replace("`r`n", "`n"))
  Write-Host "  $shown written"
}

function Install-GitConfig {
  Install-Loader '.gitconfig' @'
; Shared settings live in dotfiles; only this machine's own go here.
[include]
	path = ~/dotfiles/home/windows/.gitconfig
'@
}

function Install-PsmuxConfig {
  Install-Loader '.psmux.conf' @'
# The config lives in dotfiles.
source-file ~/dotfiles/home/windows/.psmux.conf
'@
}

# PowerShell 7's profile for every host, its Documents folder wherever Windows
# puts it. Not Windows PowerShell 5.1's: its execution policy on a new machine
# refuses every script, so a profile there would print an error at each start.
function Get-ProfilePath { Join-Path ([Environment]::GetFolderPath('MyDocuments')) 'PowerShell\profile.ps1' }

function Install-Profile {
  Install-Loader 'profile.ps1' @'
# The profile lives in dotfiles.
. ~/dotfiles/home/windows/profile.ps1
'@ (Get-ProfilePath)
}

# Marks the signing key as ultimately trusted, so git shows its signatures as good.
function Set-KeyTrust {
  $match = Select-String -LiteralPath "$Dotfiles\.gitconfig.d\common" -Pattern '^\s*signingkey\s*=\s*([0-9A-F]{40})\s*$'
  if (-not $match) { throw 'no signingkey in .gitconfig.d/common' }
  $key = $match.Matches[0].Groups[1].Value
  if (-not (Get-Command $Gpg -ErrorAction SilentlyContinue)) { throw "$Gpg not found" }

  & $Gpg --batch --list-keys $key 2>$null | Out-Null
  if ($LASTEXITCODE -ne 0) {
    throw "public key $key is not in the keyring. Export it on a machine that has it (gpg --export --armor $key > pub.asc), import it here (gpg --import pub.asc), then run this again"
  }
  if ((& $Gpg --batch --export-ownertrust 2>$null) -contains "${key}:6:") {
    Write-Host '  signing key already trusted'
    return
  }
  # From a file: gpg rejects the same line piped to it from 5.1.
  $file = [IO.Path]::GetTempFileName()
  try {
    [IO.File]::WriteAllText($file, "${key}:6:`n")
    & $Gpg --batch --import-ownertrust $file 2>$null
    if ($LASTEXITCODE -ne 0) { throw "gpg --import-ownertrust exited with $LASTEXITCODE" }
  } finally { Remove-Item -LiteralPath $file }
  Write-Host '  signing key marked trusted'
}

function Get-UserVariable([string]$Name) { [Environment]::GetEnvironmentVariable($Name, 'User') }
function Set-UserVariable([string]$Name, [string]$Value) { [Environment]::SetEnvironmentVariable($Name, $Value, 'User') }

# Python is only ever used through uv, as env.sh sets it for the other OSes.
# Windows also registers a Python, for the py launcher to find.
function Set-UvSettings {
  $settings = [ordered]@{
    UV_PYTHON_PREFERENCE       = 'only-managed'
    UV_PYTHON_INSTALL_BIN      = '0'
    UV_PYTHON_INSTALL_REGISTRY = '0'
  }
  foreach ($name in $settings.Keys) {
    if ((Get-UserVariable $name) -eq $settings[$name]) { Write-Host "  $name already set"; continue }
    Set-UserVariable $name $settings[$name]
    Write-Host "  $name=$($settings[$name])"
  }
}

function Get-PnpmMajor {
  $match = Select-String -LiteralPath "$Dotfiles\setup\versions" -Pattern '^PNPM_MAJOR=(\d+)\s*$'
  if (-not $match) { throw 'no PNPM_MAJOR in setup/versions' }
  $match.Matches[0].Groups[1].Value
}
# From the drive's root: inside a project, a package.json packageManager field
# would pick the pnpm that runs.
function Get-PnpmVersion([string]$Exe) {
  Push-Location -LiteralPath "$env:SystemDrive\"
  try { & $Exe --version } finally { Pop-Location }
}
function Save-PnpmInstaller([string]$File) {
  Invoke-WebRequest -UseBasicParsing -Uri 'https://get.pnpm.io/install.ps1' -OutFile $File
}
# The installer reads the version from PNPM_VERSION, and a bare major picks that
# major's newest release.
function Invoke-PnpmInstaller([string]$File, [string]$Major) {
  $before = $env:PNPM_VERSION
  $env:PNPM_VERSION = $Major
  try { & (Get-Process -Id $PID).Path -NoProfile -ExecutionPolicy Bypass -File $File }
  finally { $env:PNPM_VERSION = $before }
}

# pnpm from its own installer, at the major in setup/versions, as
# setup/install-pnpm.sh does on the other OSes; not corepack's. The installer's
# pnpm setup sets PNPM_HOME and puts pnpm on the user Path itself.
function Install-Pnpm {
  $major = Get-PnpmMajor
  $pnpmHome = Get-UserVariable 'PNPM_HOME'
  if (-not $pnpmHome) { $pnpmHome = Join-Path $env:LOCALAPPDATA 'pnpm' }
  $exe = @("$pnpmHome\bin\pnpm.exe", "$pnpmHome\pnpm.exe") | Where-Object { Test-Path -LiteralPath $_ } | Select-Object -First 1
  if ($exe) {
    $installed = "$(Get-PnpmVersion $exe)".Trim()
    if ($installed.Split('.')[0] -eq $major) { Write-Host "  pnpm $installed already installed at $exe"; return }
    Write-Host "  pnpm $installed at $exe is not major $major; installing it"
  }
  $dir = Join-Path ([IO.Path]::GetTempPath()) ([guid]::NewGuid())
  New-Item -ItemType Directory $dir | Out-Null
  try {
    # Downloaded whole first, so a cut-short download is never run.
    Save-PnpmInstaller "$dir\install.ps1"
    Invoke-PnpmInstaller "$dir\install.ps1" $major
    if ($LASTEXITCODE -ne 0) { throw "pnpm's installer exited with $LASTEXITCODE" }
  } finally { Remove-Item -LiteralPath $dir -Recurse -Force }
}

function Invoke-Setup {
  $script:Failed = @()
  Invoke-Step 'winget packages' { Install-Packages }
  Invoke-Step 'git config' { Install-GitConfig }
  Invoke-Step 'psmux config' { Install-PsmuxConfig }
  Invoke-Step 'PowerShell profile' { Install-Profile }
  Invoke-Step 'GPG key trust' { Set-KeyTrust }
  Invoke-Step 'uv settings' { Set-UvSettings }
  Invoke-Step 'pnpm' { Install-Pnpm }
  if ($script:Failed) {
    Write-Host "these steps failed: $($script:Failed -join ', ')" -ForegroundColor Red
    return
  }
  Write-Host 'Done. Restart the terminal to pick up new packages and settings.'
}

if ($MyInvocation.InvocationName -ne '.') {
  Invoke-Setup
  if ($script:Failed) { exit 1 }
  exit 0
}
