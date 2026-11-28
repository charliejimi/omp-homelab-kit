# Security policy

## What this kit can change

The guest installer can install operating-system packages, place a pinned OMP
binary in the current user's home directory, and optionally enable OpenSSH.
The networking helper can add one Netplan file for a specifically identified
MAC address. The Hyper-V helper can create a new VM, dynamic VHDX, dedicated
internal switch, and host-only address.

Every destructive boundary is fail-closed:

- Existing VMs, VHDX files, SSH aliases, and differing Netplan files are never
  overwritten.
- Downloads are accepted only when their SHA-256 matches
  `config/versions.json`.
- A partially created VM is left in place for inspection instead of being
  automatically deleted.

## Credentials

This project never asks for, reads, validates, logs, or stores provider API
keys. Authenticate inside OMP with `/login`. Do not put credentials in command
arguments, screenshots, issue reports, repository files, or shell history.

API keys also need permission for the service they call. A syntactically valid
key can still return `permission_denied` when its account or service role is
not enabled.

## Trust boundaries

The kit downloads pinned artifacts from official Ubuntu release infrastructure
and OMP's documented build service. Review `config/versions.json`,
`THIRD_PARTY_NOTICES.md`, and the scripts before running them. Run guest scripts
as a normal user so that privileged changes remain visible through `sudo`.

The VM is not exposed to the public internet by this project. The default
Hyper-V design uses one outbound adapter and one private internal switch.

## Reporting a vulnerability

Do not open a public issue containing credentials or exploit details. Use the
repository's private GitHub security-advisory reporting flow. Include the
affected release, operating system, reproduction steps, and sanitized logs.
