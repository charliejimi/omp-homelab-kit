#Requires -Version 5.1

[CmdletBinding()]
param(
    [string]$Alias = "omp-homelab",
    [Parameter(Mandatory)]
    [string]$HostName,
    [Parameter(Mandatory)]
    [string]$User,
    [string]$IdentityFile = (Join-Path $HOME ".ssh\omp-homelab_ed25519"),
    [switch]$GenerateKey
)

$ErrorActionPreference = "Stop"

if ($Alias -notmatch '^[A-Za-z0-9][A-Za-z0-9._-]{0,63}$') {
    throw "Invalid SSH alias: $Alias"
}
if ($User -notmatch '^[A-Za-z_][A-Za-z0-9_-]{0,31}$') {
    throw "Invalid SSH user: $User"
}
if ($HostName -notmatch '^[A-Za-z0-9][A-Za-z0-9.:-]{0,252}$') {
    throw "Invalid SSH host name or address: $HostName"
}

$sshDirectory = Join-Path $HOME ".ssh"
$configPath = Join-Path $sshDirectory "config"
New-Item -ItemType Directory -Force -Path $sshDirectory | Out-Null

if (-not (Test-Path -LiteralPath $IdentityFile)) {
    if (-not $GenerateKey) {
        throw "SSH private key is missing: $IdentityFile. Re-run with -GenerateKey or provide -IdentityFile."
    }
    New-Item `
        -ItemType Directory `
        -Force `
        -Path (Split-Path -Parent $IdentityFile) | Out-Null
    $sshKeygen = Get-Command ssh-keygen.exe -ErrorAction Stop
    Write-Information `
        "ssh-keygen will ask for an optional passphrase." `
        -InformationAction Continue
    & $sshKeygen.Source -t ed25519 -f $IdentityFile -C $Alias
    if ($LASTEXITCODE -ne 0) {
        throw "ssh-keygen failed with exit code $LASTEXITCODE."
    }
}
if (-not (Test-Path -LiteralPath "$IdentityFile.pub")) {
    throw "SSH public key is missing: $IdentityFile.pub"
}

$existing = if (Test-Path -LiteralPath $configPath) {
    Get-Content -LiteralPath $configPath -Raw
}
else {
    ""
}
$begin = "# BEGIN omp-homelab-kit $Alias"
$end = "# END omp-homelab-kit $Alias"

if ($existing.Contains($begin) -or $existing.Contains($end)) {
    throw "A managed block for '$Alias' already exists. Remove it before changing this alias."
}
if ($existing -match "(?im)^\s*Host\s+$([regex]::Escape($Alias))\s*$") {
    throw "SSH config already defines Host '$Alias'; refusing to overwrite it."
}

$identityForSsh = $IdentityFile.Replace("\", "/")
$block = @"
$begin
Host $Alias
    HostName $HostName
    User $User
    IdentityFile $identityForSsh
    IdentitiesOnly yes
    ServerAliveInterval 30
$end
"@

$separator = if ($existing.Length -gt 0 -and -not $existing.EndsWith("`n")) {
    "`r`n"
}
else {
    ""
}
$utf8WithoutBom = New-Object System.Text.UTF8Encoding($false)
[System.IO.File]::AppendAllText(
    $configPath,
    "$separator$block`r`n",
    $utf8WithoutBom
)

Write-Information `
    "Added SSH alias '$Alias' to $configPath." `
    -InformationAction Continue
Write-Information `
    "Install the public key in the guest before connecting:" `
    -InformationAction Continue
Write-Information `
    "  Get-Content `"$IdentityFile.pub`" | ssh ${User}@${HostName} `"umask 077; mkdir -p ~/.ssh; cat >> ~/.ssh/authorized_keys`"" `
    -InformationAction Continue
Write-Information "Then connect with: ssh $Alias" -InformationAction Continue
