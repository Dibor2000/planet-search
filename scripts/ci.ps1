$ErrorActionPreference = 'Stop'

if (-not (Get-Command flutter -ErrorAction SilentlyContinue)) {
    $flutterBin = 'C:\src\flutter\bin'
    if (Test-Path $flutterBin) {
        $env:Path = "$flutterBin;$env:Path"
    }
}

if (-not (Get-Command git -ErrorAction SilentlyContinue)) {
    $gitCmd = 'C:\Program Files\Git\cmd'
    if (Test-Path $gitCmd) {
        $env:Path = "$gitCmd;$env:Path"
    }
}

$RepoRoot = Split-Path -Parent $PSScriptRoot
$CoreDir = Join-Path $RepoRoot 'packages\core'
$DesktopDir = Join-Path $RepoRoot 'apps\desktop'

function Invoke-Step {
    param(
        [Parameter(Mandatory = $true)][string]$WorkingDirectory,
        [Parameter(Mandatory = $true)][string]$Label,
        [Parameter(Mandatory = $true)][scriptblock]$Command
    )

    Write-Host "==> $Label"
    Push-Location $WorkingDirectory
    try {
        & $Command
        if ($LASTEXITCODE -ne 0) {
            Write-Error "$Label failed with exit code $LASTEXITCODE"
            exit $LASTEXITCODE
        }
    }
    finally {
        Pop-Location
    }
}

Invoke-Step -WorkingDirectory $CoreDir -Label 'core: dart analyze' -Command { dart analyze }
Invoke-Step -WorkingDirectory $CoreDir -Label 'core: dart test' -Command { dart test }
Invoke-Step -WorkingDirectory $DesktopDir -Label 'desktop: flutter gen-l10n' -Command { flutter gen-l10n }
Invoke-Step -WorkingDirectory $DesktopDir -Label 'desktop: flutter analyze' -Command { flutter analyze }
Invoke-Step -WorkingDirectory $DesktopDir -Label 'desktop: flutter test' -Command { flutter test }

Write-Host 'All CI checks passed.'
exit 0
