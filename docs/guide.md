# OMP homelab guide

This guide has two entry points:

1. Use an Ubuntu Server VM you already trust.
2. Create a dedicated Ubuntu Server VM with Windows Hyper-V.

The end state is the same: OMP runs as an unprivileged Linux user, provider
authentication stays inside OMP, and SSH uses a private host-only network.

## Requirements

Guest requirements:

- Ubuntu Server 24.04 or 26.04 on x86-64.
- At least 4 GB RAM and 40 GB disk; 8 GB RAM and 80 GB disk are recommended.
- Outbound HTTPS access to the pinned OMP download.
- A normal user with `sudo`.

Optional Hyper-V host requirements:

- Windows 10/11 Pro or Enterprise with Hyper-V enabled.
- Administrator access for VM and virtual-switch creation.
- At least 8 GB of available host RAM and enough space for an 80 GB dynamic
  VHDX.

## Path A: install in an existing Ubuntu VM

Log in as the user who will run OMP. Do not become root.

```bash
sudo apt-get update
sudo apt-get install -y ca-certificates git
git clone https://github.com/charliejimi/omp-homelab-kit.git
cd omp-homelab-kit
./scripts/install-omp.sh --enable-ssh
./scripts/verify-omp.sh --expect-ssh
```

Open a new shell so `~/.local/bin` is on `PATH`, then start OMP:

```bash
omp
```

Inside OMP, enter `/login`, select a provider, and complete that provider's
flow. The installer does not receive the credential.

## Path B: create a Hyper-V VM

### 1. Download a verified Ubuntu ISO

Open PowerShell as your normal Windows user:

```powershell
git clone https://github.com/charliejimi/omp-homelab-kit.git
Set-Location omp-homelab-kit
.\windows\Get-UbuntuIso.ps1 -Version 26.04.1
```

Use `-Version 24.04.5` for the supported Ubuntu 24.04 LTS image. If a file
already exists, the helper verifies it and refuses to replace a mismatched
file.

### 2. Create the VM

Open a new Windows PowerShell window **as Administrator**, return to the
repository, and run:

```powershell
$iso = "$HOME\Downloads\omp-homelab\ubuntu-26.04.1-live-server-amd64.iso"
.\windows\New-OmpHomelabVm.ps1 -IsoPath $iso
```

Defaults:

- VM: `Omp-Homelab`
- Generation 2, Secure Boot enabled for Ubuntu
- 2 virtual CPUs
- Static 8 GB RAM
- Dynamic 80 GB VHDX
- Hyper-V `Default Switch` for outbound access
- Dedicated `Omp-Homelab-Internal` switch at `192.168.250.1/24`
- Suggested guest address `192.168.250.3/24`

The helper writes non-secret connection details to
`~/Hyper-V/Omp-Homelab/vm-info.json`. It stops before changing anything when
the VM name, VHDX, output file, or network settings conflict with existing
resources.

### 3. Install Ubuntu

In the VM console:

1. Select the normal Ubuntu Server installation.
2. Use the whole virtual disk with LVM.
3. Create your own Linux username and strong password.
4. Select the OpenSSH Server option.
5. Do not import credentials or sessions from another machine.
6. Finish the installation and shut down the guest.

After shutdown, detach the ISO and make the virtual disk the first boot device
from an elevated PowerShell:

```powershell
Set-VMDvdDrive -VMName Omp-Homelab -Path $null
$disk = Get-VMHardDiskDrive -VMName Omp-Homelab |
    Where-Object ControllerLocation -eq 0 |
    Select-Object -First 1
Set-VMFirmware -VMName Omp-Homelab -FirstBootDevice $disk
Start-VM -Name Omp-Homelab
```

### 4. Configure the private guest address

Read `hostOnlyMacAddress` from `vm-info.json`. In the Ubuntu console, clone
this repository and pass that MAC to the guest helper:

```bash
git clone https://github.com/charliejimi/omp-homelab-kit.git
cd omp-homelab-kit
./scripts/configure-hostonly.sh \
  --mac 00:15:5d:01:02:03 \
  --address 192.168.250.3/24
```

Replace the example MAC with the value from your own file. The helper matches
only that interface and does not add a default gateway, so outbound traffic
continues through the Hyper-V Default Switch.

### 5. Add an SSH alias

On Windows, from the repository:

```powershell
.\windows\Add-OmpHomelabSshConfig.ps1 `
    -HostName 192.168.250.3 `
    -User YOUR_LINUX_USER `
    -GenerateKey
```

The helper creates an SSH config block but does not transmit a private key.
Run the public-key installation command it prints, enter the Linux password
once, and then connect:

```powershell
ssh omp-homelab
```

### 6. Install and verify OMP

Over SSH:

```bash
cd ~/omp-homelab-kit
./scripts/install-omp.sh --enable-ssh
./scripts/verify-omp.sh \
  --expect-ssh \
  --expect-address 192.168.250.3/24
```

Start a new shell and run `omp`.

## Provider authentication

Use `/login` inside OMP. This keeps secrets out of the installation command,
Git history, screenshots, and shell history.

For Cursor, select the official Cursor flow. A user or API key must also have
permission for the requested service. If a request immediately returns
`permission_denied` with zero tokens, check the account's service permissions
before reinstalling OMP.

For a custom OpenAI-compatible endpoint, follow OMP's current provider
documentation and refer to credentials through environment variables. Never
commit a real key or private endpoint to this repository.

## Updating

This kit intentionally pins OMP. Upgrade by updating `config/versions.json`
to a reviewed upstream release and rerunning the installer. Running OMP's own
updater moves outside this manifest; `verify-omp.sh` will then report a version
or checksum difference until the kit is updated.

## Uninstalling

Remove only the binary installed by this kit:

```bash
rm -f "$HOME/.local/bin/omp"
```

OMP keeps sessions, settings, and credentials under `~/.omp`. Back up anything
you need before removing that directory. The VM and VHDX are never deleted by
the guest scripts.

## Troubleshooting

### `permission_denied`

The provider received the credential but rejected its authorization. Confirm
that the key belongs to the correct provider, is active, and has access to the
requested service or model.

### `omp: command not found`

Open a new login shell, or run:

```bash
export PATH="$HOME/.local/bin:$PATH"
```

### Host-only SSH stops working

Open the VM console and run:

```bash
ip -br -4 address
sudo netplan generate
sudo netplan apply
systemctl status ssh --no-pager
```

Verify that the MAC in `/etc/netplan/90-omp-homelab-hostonly.yaml` matches the
Hyper-V adapter.

### Hyper-V helper refuses to continue

The helper treats an existing VM, disk, output file, or conflicting switch
address as protected data. Choose a new VM name/root or inspect and remove the
old resource yourself; the helper will not delete it.
