# Windows bootstrap: runs setup/windows/setup.ps1. setup.sh is the same for the
# other OSes.
& "$PSScriptRoot\setup\windows\setup.ps1"
exit $LASTEXITCODE
