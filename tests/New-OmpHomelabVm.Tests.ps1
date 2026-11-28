Describe "New-OmpHomelabVm safety structure" {
    BeforeAll {
        $scriptPath = Join-Path $PSScriptRoot "..\windows\New-OmpHomelabVm.ps1"
        $source = Get-Content -LiteralPath $scriptPath -Raw
        $tokens = $null
        $parseErrors = $null
        $ast = [System.Management.Automation.Language.Parser]::ParseFile(
            $scriptPath,
            [ref]$tokens,
            [ref]$parseErrors
        )
    }

    It "has valid PowerShell syntax" {
        $parseErrors | Should -BeNullOrEmpty
    }

    It "requires an elevated process" {
        $source | Should -Match '(?m)^#Requires -RunAsAdministrator\r?$'
    }

    It "checks for an existing VM before creating a VHD" {
        $guard = $source.IndexOf('if (Get-VM -Name $VmName')
        $mutation = $source.IndexOf('New-VHD')

        $guard | Should -BeGreaterThan -1
        $mutation | Should -BeGreaterThan $guard
    }

    It "checks destination paths before creating a VHD" {
        $guard = $source.IndexOf('foreach ($path in @($vmPath, $diskPath, $infoPath))')
        $mutation = $source.IndexOf('New-VHD')

        $guard | Should -BeGreaterThan -1
        $mutation | Should -BeGreaterThan $guard
    }

    It "contains no automatic VM or VHD deletion command" {
        $commandNames = $ast.FindAll(
            { param($node) $node -is [System.Management.Automation.Language.CommandAst] },
            $true
        ) | ForEach-Object { $_.GetCommandName() }

        $commandNames | Should -Not -Contain "Remove-VM"
        $commandNames | Should -Not -Contain "Remove-VHD"
    }

    It "uses a static MAC for the host-only adapter" {
        $source | Should -Match 'Set-VMNetworkAdapter[\s\S]+-StaticMacAddress'
    }
}
