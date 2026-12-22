[CmdletBinding()]
param(
    [ValidateSet('Status','Setup','Test','Build','Devices','Install','Xcode')]
    [string]$Action = 'Status',
    [string]$Distribution = 'Ubuntu-24.04'
)
$ErrorActionPreference = 'Stop'
if ($Action -eq 'Status') {
    if (Get-Command wsl.exe -ErrorAction SilentlyContinue) {
        wsl.exe --list --verbose
    } else { Write-Warning 'Install WSL 2 before setup.' }
    if (Get-Command usbipd.exe -ErrorAction SilentlyContinue) {
        usbipd.exe list
    } else { Write-Warning 'Install usbipd-win before USB deployment.' }
    return
}
if (-not (Get-Command wsl.exe -ErrorAction SilentlyContinue)) {
    throw 'See README.md to install WSL 2 and Ubuntu first.'
}
$operation = $Action.ToLowerInvariant()
wsl.exe --distribution $Distribution --cd $PSScriptRoot --exec bash scripts/riff.sh $operation
if ($LASTEXITCODE -ne 0) {
    throw "Riff $Action failed (exit $LASTEXITCODE). Check the output above and README.md."
}
