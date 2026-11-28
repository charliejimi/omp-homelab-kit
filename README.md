# OMP Homelab Kit

[繁體中文](README.zh-TW.md)

A reproducible, security-conscious way to run the official
[OMP coding agent](https://github.com/can1357/oh-my-pi) in an Ubuntu home-lab
VM. Bring your own provider account or API key; this kit never handles the
credential itself.

This is an independent community project. It is not affiliated with or
endorsed by OMP, Cursor, Canonical, or Microsoft.

## What is included

- A pinned, SHA-256-verified OMP installer for Ubuntu 24.04 and 26.04.
- A verification script that checks the binary without reading credentials.
- Optional Windows Hyper-V helpers for a Generation 2 VM with an isolated
  host-only network.
- English and Traditional Chinese setup, provider, and troubleshooting
  instructions.
- Tests and CI checks for shell scripts, PowerShell safety, and secrets.

No VM image, Ubuntu ISO, provider key, session, model data, or private
extension is included.

## Quick start on an existing Ubuntu VM

```bash
git clone https://github.com/charliejimi/omp-homelab-kit.git
cd omp-homelab-kit
./scripts/install-omp.sh --enable-ssh
./scripts/verify-omp.sh --expect-ssh
```

Open a new shell, run `omp`, then use `/login` inside OMP to choose your
provider. Cursor users can select the official Cursor login flow. A key must
have permission for the service it calls; `permission_denied` is an account or
service-authorization problem, not an installer failure.

## Build a Hyper-V homelab

Windows 10/11 Pro or Enterprise with Hyper-V and administrator access is
required. The helper refuses to overwrite an existing VM or disk.

```powershell
git clone https://github.com/charliejimi/omp-homelab-kit.git
Set-Location omp-homelab-kit
.\windows\Get-UbuntuIso.ps1
```

Then follow the complete [English guide](docs/guide.md) or
[繁體中文指南](docs/guide.zh-TW.md) to create the VM, install Ubuntu, configure
host-only networking, and add an SSH alias.

## Pinned releases

`config/versions.json` is the source of truth for supported Ubuntu media and
OMP binaries. Downloads are installed only after their size and SHA-256 match
the manifest. Update the manifest through a reviewed pull request when
upgrading.

## Security

Read [SECURITY.md](SECURITY.md) before running scripts with `sudo` or
administrator rights. Never paste an API key into an issue, command argument,
book screenshot, or repository file.

## License

The kit's original scripts and documentation are MIT licensed. Downloaded
third-party software retains its own license; see
[THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md).
