#Requires -Version 5.1

[CmdletBinding()]
param(
    [string]$Version,
    [string]$DestinationDirectory = (Join-Path $HOME "Downloads\omp-homelab")
)

$ErrorActionPreference = "Stop"
$root = Split-Path -Parent $PSScriptRoot
$versionsPath = Join-Path $root "config\versions.json"
$versions = Get-Content -LiteralPath $versionsPath -Raw | ConvertFrom-Json

if ([string]::IsNullOrWhiteSpace($Version)) {
    $Version = $versions.ubuntu.defaultVersion
}

$releaseProperty = $versions.ubuntu.releases.PSObject.Properties[$Version]
if ($null -eq $releaseProperty) {
    $supported = $versions.ubuntu.releases.PSObject.Properties.Name -join ", "
    throw "Unsupported Ubuntu version '$Version'. Supported versions: $supported"
}
$release = $releaseProperty.Value

New-Item -ItemType Directory -Force -Path $DestinationDirectory | Out-Null
$destination = Join-Path $DestinationDirectory $release.fileName

if (Test-Path -LiteralPath $destination) {
    $existingHash = (Get-FileHash -LiteralPath $destination -Algorithm SHA256).Hash
    if ($existingHash -ne $release.sha256) {
        throw "Existing ISO checksum mismatch; refusing to overwrite: $destination"
    }
    Write-Information "Verified existing Ubuntu $Version ISO." -InformationAction Continue
}
else {
    $temporary = "$destination.download-$PID"
    try {
        Write-Information `
            "Downloading Ubuntu $Version Server from the official release site..." `
            -InformationAction Continue
        Invoke-WebRequest `
            -Uri $release.url `
            -OutFile $temporary `
            -UseBasicParsing

        $actualHash = (Get-FileHash -LiteralPath $temporary -Algorithm SHA256).Hash
        if ($actualHash -ne $release.sha256) {
            throw "Downloaded ISO checksum mismatch. Expected $($release.sha256); got $actualHash."
        }
        Move-Item -LiteralPath $temporary -Destination $destination
        Write-Information "Downloaded and verified Ubuntu $Version." -InformationAction Continue
    }
    finally {
        if (Test-Path -LiteralPath $temporary) {
            Remove-Item -LiteralPath $temporary -Force
        }
    }
}

[pscustomobject]@{
    Version = $Version
    Path = $destination
    SHA256 = $release.sha256
}
