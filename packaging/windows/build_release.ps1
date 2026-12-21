<#
.SYNOPSIS
    Builds and packages Patent Search Desktop for Windows (PowerShell 5.1 compatible).
.DESCRIPTION
    1. Runs ..\..\scripts\ci.ps1 (unless -SkipCi is specified).
    2. Runs `flutter build windows --release` in ..\..\apps\desktop.
    3. Optionally compiles ..\..\packaging\windows\installer.iss with Inno Setup (iscc.exe) if installed.
    4. Computes SHA-256 and byte size of the release artifact.
    5. Generates update_manifest.json matching UpdateManifest.fromJson in packages/core.
#>
[CmdletBinding()]
param(
    [string]$Version = '1.0.0',
    [string]$DownloadBaseUrl = 'https://releases.example.com/patent-search',
    [string]$ChangelogRu = 'Стабильный релиз Patent Search Desktop.',
    [string]$ChangelogEn = 'Stable release of Patent Search Desktop.',
    [string]$MinSupportedVersion = '1.0.0',
    [switch]$Mandatory,
    [switch]$SkipCi,
    [switch]$SkipInstaller
)

$ErrorActionPreference = 'Stop'

function Resolve-ToolPath {
    param(
        [Parameter(Mandatory = $true)][string]$CommandName,
        [string[]]$FallbackPaths = @()
    )

    $cmd = Get-Command $CommandName -ErrorAction SilentlyContinue
    if ($null -ne $cmd) {
        return $cmd.Source
    }

    foreach ($candidate in $FallbackPaths) {
        if (-not [string]::IsNullOrWhiteSpace($candidate) -and (Test-Path $candidate)) {
            return $candidate
        }
    }

    return $null
}

$PackagingWindowsDir = $PSScriptRoot
$RepoRoot = Split-Path -Parent (Split-Path -Parent $PackagingWindowsDir)
$CiScript = Join-Path $RepoRoot 'scripts\ci.ps1'
$DesktopDir = Join-Path $RepoRoot 'apps\desktop'
$ReleaseDir = Join-Path $DesktopDir 'build\windows\x64\runner\Release'
$ReleaseExe = Join-Path $ReleaseDir 'patent_search_desktop.exe'
$InstallerScript = Join-Path $PackagingWindowsDir 'installer.iss'
$OutputDir = Join-Path $PackagingWindowsDir 'output'
$ManifestOutputPath = Join-Path $OutputDir 'update_manifest.json'

if (-not (Get-Command flutter -ErrorAction SilentlyContinue)) {
    $flutterBin = 'C:\src\flutter\bin'
    if (Test-Path $flutterBin) {
        $env:Path = "$flutterBin;$env:Path"
    }
}

$flutterExe = Resolve-ToolPath -CommandName 'flutter'
if ($null -eq $flutterExe) {
    Write-Error 'Flutter CLI not found in PATH or C:\src\flutter\bin.'
    exit 1
}

if (-not $SkipCi) {
    if (-not (Test-Path $CiScript)) {
        Write-Error "CI script not found: $CiScript"
        exit 1
    }

    Write-Host "==> Running CI checks ($CiScript)"
    & powershell -ExecutionPolicy Bypass -File $CiScript
    if ($LASTEXITCODE -ne 0) {
        Write-Error "CI script failed with exit code $LASTEXITCODE."
        exit $LASTEXITCODE
    }
}
else {
    Write-Host '==> Skipping CI checks (-SkipCi)'
}

Write-Host '==> Building Flutter Windows Release'
Push-Location $DesktopDir
try {
    & flutter build windows --release
    if ($LASTEXITCODE -ne 0) {
        Write-Error "flutter build windows --release failed with exit code $LASTEXITCODE."
        exit $LASTEXITCODE
    }
}
finally {
    Pop-Location
}

if (-not (Test-Path $ReleaseExe)) {
    Write-Error "Expected release executable was not produced: $ReleaseExe"
    exit 1
}

if (-not (Test-Path $OutputDir)) {
    New-Item -ItemType Directory -Path $OutputDir -Force | Out-Null
}

$ArtifactPath = $ReleaseExe
$InstallerFileName = "PatentSearch-Setup-$Version.exe"
$ExpectedInstallerPath = Join-Path $OutputDir $InstallerFileName

if (-not $SkipInstaller) {
    $isccPath = Resolve-ToolPath -CommandName 'iscc' -FallbackPaths @(
        "$env:LOCALAPPDATA\Programs\Inno Setup 6\ISCC.exe",
        "${env:ProgramFiles(x86)}\Inno Setup 6\ISCC.exe",
        "$env:ProgramFiles\Inno Setup 6\ISCC.exe"
    )

    if ($null -ne $isccPath) {
        Write-Host "==> Packaging Inno Setup installer via $isccPath"
        & $isccPath "/DMyAppVersion=$Version" $InstallerScript
        if ($LASTEXITCODE -ne 0) {
            Write-Error "Inno Setup compiler failed with exit code $LASTEXITCODE."
            exit $LASTEXITCODE
        }

        if (-not (Test-Path $ExpectedInstallerPath)) {
            Write-Error "Installer artifact not found after ISCC build: $ExpectedInstallerPath"
            exit 1
        }
        $ArtifactPath = $ExpectedInstallerPath
    }
    else {
        Write-Warning 'Inno Setup (iscc.exe) not found. Skipping installer creation and hashing patent_search_desktop.exe instead.'
    }
}
else {
    Write-Host '==> Skipping Inno Setup packaging (-SkipInstaller)'
}

Write-Host "==> Computing SHA-256 for $ArtifactPath"
$hashResult = Get-FileHash -Path $ArtifactPath -Algorithm SHA256
$sha256Lower = $hashResult.Hash.ToLowerInvariant()
$artifactInfo = Get-Item -Path $ArtifactPath
$sizeBytes = [int64]$artifactInfo.Length
$artifactFileName = $artifactInfo.Name
$trimmedBaseUrl = $DownloadBaseUrl.TrimEnd('/')
$downloadUrl = "$trimmedBaseUrl/v$Version/$artifactFileName"
$releaseDateUtc = (Get-Date).ToUniversalTime().ToString('yyyy-MM-ddTHH:mm:ssZ')

$manifestObject = [ordered]@{
    version             = $Version
    releaseDate         = $releaseDateUtc
    changelogRu         = $ChangelogRu
    changelogEn         = $ChangelogEn
    downloadUrl         = $downloadUrl
    sha256              = $sha256Lower
    sizeBytes           = $sizeBytes
    mandatory           = [bool]$Mandatory
    minSupportedVersion = $MinSupportedVersion
}

$manifestJson = $manifestObject | ConvertTo-Json -Depth 4
$utf8NoBom = New-Object System.Text.UTF8Encoding($false)
[System.IO.File]::WriteAllText($ManifestOutputPath, ($manifestJson + "`n"), $utf8NoBom)

Write-Host "==> Release artifact: $ArtifactPath"
Write-Host "==> Size (bytes):     $sizeBytes"
Write-Host "==> SHA-256:          $sha256Lower"
Write-Host "==> Update manifest:  $ManifestOutputPath"
exit 0
