#Requires -Version 7.4
# PowerShell 7's profile, loaded by the one setup.ps1 writes.

# fnm (Node version manager), as os/<os>.rc.sh loads it for the other shells.
if (Get-Command fnm -ErrorAction SilentlyContinue) {
  fnm env --use-on-cd --shell powershell | Out-String | Invoke-Expression
}
