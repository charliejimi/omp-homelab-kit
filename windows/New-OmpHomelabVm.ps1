#Requires -Version 5.1
#Requires -RunAsAdministrator

[CmdletBinding()]
param(
    [string]$VmName = "Omp-Homelab",
    [Parameter(Mandatory)]
    [string]$IsoPath,
    [string]$VmRoot = (Join-Path $HOME "Hyper-V\Omp-Homelab"),
    [ValidateRange(1, 64)]
    [int]$ProcessorCount = 2,
    [ValidateRange(4, 256)]
    [int]$MemoryGB = 8,
    [ValidateRange(40, 2048)]
    [int]$DiskGB = 80,
    [string]$InternetSwitch = "Default Switch",
    [string]$HostOnlySwitch = "Omp-Homelab-Internal",
    [string]$HostAddress = "192.168.250.1",
    [string]$SuggestedGuestAddress = "192.168.250.3",
    [ValidateRange(8, 30)]
    [int]$PrefixLength = 24,
    [switch]$DontStart
)

$ErrorActionPreference = "Stop"

function Format-MacAddress {
    param([Parameter(Mandatory)][string]$MacAddress)
    if ($MacAddress -notmatch '^[0-9A-Fa-f]{12}$') {
        throw "Unexpected Hyper-V MAC address: $MacAddress"
    }
    return (($MacAddress -split '(.{2})' | Where-Object { $_ }) -join ":").ToLowerInvariant()
}

function Test-SameIpv4Subnet {
    param(
        [Parameter(Mandatory)]
        [System.Net.IPAddress]$First,
        [Parameter(Mandatory)]
        [System.Net.IPAddress]$Second,
        [Parameter(Mandatory)]
        [int]$Bits
    )

    $firstBytes = $First.GetAddressBytes()
    $secondBytes = $Second.GetAddressBytes()
    for ($index = 0; $index -lt 4; $index++) {
        $byteBits = [Math]::Min([Math]::Max($Bits - ($index * 8), 0), 8)
        if ($byteBits -eq 0) {
            break
        }
        $mask = [byte]((0xFF -shl (8 - $byteBits)) -band 0xFF)
        if (($firstBytes[$index] -band $mask) -ne ($secondBytes[$index] -band $mask)) {
            return $false
        }
    }
    return $true
}

if ($VmName -notmatch '^[A-Za-z0-9][A-Za-z0-9._-]{0,63}$') {
    throw "VM name contains unsupported characters: $VmName"
}
$parsedHostAddress = $null
$parsedGuestAddress = $null
if (-not [System.Net.IPAddress]::TryParse($HostAddress, [ref]$parsedHostAddress)) {
    throw "Invalid host-only host address: $HostAddress"
}
if (-not [System.Net.IPAddress]::TryParse($SuggestedGuestAddress, [ref]$parsedGuestAddress)) {
    throw "Invalid suggested guest address: $SuggestedGuestAddress"
}
if (
    $parsedHostAddress.AddressFamily -ne [System.Net.Sockets.AddressFamily]::InterNetwork -or
    $parsedGuestAddress.AddressFamily -ne [System.Net.Sockets.AddressFamily]::InterNetwork
) {
    throw "Host-only addresses must be IPv4."
}
if ($HostAddress -eq $SuggestedGuestAddress) {
    throw "Host and suggested guest addresses must be different."
}
if (-not (Test-SameIpv4Subnet `
    -First $parsedHostAddress `
    -Second $parsedGuestAddress `
    -Bits $PrefixLength)) {
    throw "Host and suggested guest addresses must be in the same subnet."
}

Import-Module Hyper-V -ErrorAction Stop
Import-Module NetTCPIP -ErrorAction Stop

$resolvedIso = (Resolve-Path -LiteralPath $IsoPath).Path
$root = Split-Path -Parent $PSScriptRoot
$versions = Get-Content `
    -LiteralPath (Join-Path $root "config\versions.json") `
    -Raw | ConvertFrom-Json
$isoName = Split-Path -Leaf $resolvedIso
$knownRelease = $versions.ubuntu.releases.PSObject.Properties |
    Where-Object { $_.Value.fileName -eq $isoName } |
    Select-Object -First 1
if ($null -eq $knownRelease) {
    throw "ISO '$isoName' is not pinned in config/versions.json."
}
$actualIsoHash = (Get-FileHash -LiteralPath $resolvedIso -Algorithm SHA256).Hash
if ($actualIsoHash -ne $knownRelease.Value.sha256) {
    throw "Ubuntu ISO checksum mismatch. Expected $($knownRelease.Value.sha256); got $actualIsoHash."
}

if (Get-VM -Name $VmName -ErrorAction SilentlyContinue) {
    throw "A VM named '$VmName' already exists. Nothing was changed."
}

$vmPath = Join-Path $VmRoot "vm"
$diskPath = Join-Path $VmRoot "disks\$VmName.vhdx"
$infoPath = Join-Path $VmRoot "vm-info.json"
foreach ($path in @($vmPath, $diskPath, $infoPath)) {
    if (Test-Path -LiteralPath $path) {
        throw "Destination already exists; refusing to overwrite: $path"
    }
}

$internet = Get-VMSwitch -Name $InternetSwitch -ErrorAction Stop
$hostOnly = Get-VMSwitch -Name $HostOnlySwitch -ErrorAction SilentlyContinue
if ($null -eq $hostOnly) {
    $hostOnly = New-VMSwitch -Name $HostOnlySwitch -SwitchType Internal
}
elseif ($hostOnly.SwitchType -ne "Internal") {
    throw "Existing switch '$HostOnlySwitch' is not an Internal switch."
}

$hostAdapter = Get-NetAdapter -Name "vEthernet ($HostOnlySwitch)" -ErrorAction Stop
$hostAddresses = @(
    Get-NetIPAddress `
        -InterfaceIndex $hostAdapter.ifIndex `
        -AddressFamily IPv4 `
        -ErrorAction SilentlyContinue |
        Where-Object { $_.IPAddress -notlike "169.254.*" }
)
$requestedAddress = $hostAddresses |
    Where-Object {
        $_.IPAddress -eq $HostAddress -and
        $_.PrefixLength -eq $PrefixLength
    }
if ($hostAddresses.Count -gt 0 -and $null -eq $requestedAddress) {
    $current = ($hostAddresses | ForEach-Object {
        "$($_.IPAddress)/$($_.PrefixLength)"
    }) -join ", "
    throw "Switch '$HostOnlySwitch' already uses a different host address: $current"
}
if ($null -eq $requestedAddress) {
    New-NetIPAddress `
        -InterfaceIndex $hostAdapter.ifIndex `
        -IPAddress $HostAddress `
        -PrefixLength $PrefixLength | Out-Null
}

New-Item -ItemType Directory -Force `
    -Path (Split-Path $diskPath), $vmPath | Out-Null

try {
    New-VHD `
        -Path $diskPath `
        -Dynamic `
        -SizeBytes ($DiskGB * 1GB) | Out-Null

    New-VM `
        -Name $VmName `
        -Generation 2 `
        -MemoryStartupBytes ($MemoryGB * 1GB) `
        -NoVHD `
        -Path $vmPath `
        -SwitchName $internet.Name | Out-Null

    Set-VMProcessor -VMName $VmName -Count $ProcessorCount
    Set-VMMemory `
        -VMName $VmName `
        -DynamicMemoryEnabled $false `
        -StartupBytes ($MemoryGB * 1GB)
    Set-VM `
        -Name $VmName `
        -AutomaticStartAction Nothing `
        -AutomaticStopAction ShutDown `
        -AutomaticCheckpointsEnabled $false

    Add-VMHardDiskDrive `
        -VMName $VmName `
        -ControllerType SCSI `
        -ControllerNumber 0 `
        -ControllerLocation 0 `
        -Path $diskPath
    $dvd = Add-VMDvdDrive -VMName $VmName -Path $resolvedIso -Passthru
    Set-VMFirmware `
        -VMName $VmName `
        -EnableSecureBoot On `
        -SecureBootTemplate MicrosoftUEFICertificateAuthority `
        -FirstBootDevice $dvd

    Add-VMNetworkAdapter `
        -VMName $VmName `
        -Name "Omp-Homelab-HostOnly" `
        -SwitchName $HostOnlySwitch
    $adapter = Get-VMNetworkAdapter `
        -VMName $VmName `
        -Name "Omp-Homelab-HostOnly"
    Set-VMNetworkAdapter `
        -VMName $VmName `
        -Name "Omp-Homelab-HostOnly" `
        -StaticMacAddress $adapter.MacAddress
    $adapter = Get-VMNetworkAdapter `
        -VMName $VmName `
        -Name "Omp-Homelab-HostOnly"

    $result = [ordered]@{
        schemaVersion = 1
        vmName = $VmName
        ubuntuVersion = $knownRelease.Name
        diskPath = $diskPath
        processorCount = $ProcessorCount
        memoryGB = $MemoryGB
        diskGB = $DiskGB
        internetSwitch = $internet.Name
        hostOnlySwitch = $HostOnlySwitch
        hostAddress = "$HostAddress/$PrefixLength"
        suggestedGuestAddress = "$SuggestedGuestAddress/$PrefixLength"
        hostOnlyMacAddress = Format-MacAddress $adapter.MacAddress
    }
    $result | ConvertTo-Json | Set-Content `
        -LiteralPath $infoPath `
        -Encoding UTF8

    if (-not $DontStart) {
        Start-VM -Name $VmName
        Start-Process `
            "$env:SystemRoot\System32\vmconnect.exe" `
            -ArgumentList "localhost", $VmName
    }

    [pscustomobject]$result
}
catch {
    Write-Warning "VM creation stopped. Partial files or a partial '$VmName' VM may remain; they were not deleted automatically."
    throw
}
