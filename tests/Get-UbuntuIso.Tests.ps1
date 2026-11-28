Describe "Get-UbuntuIso" {
    BeforeAll {
        $scriptPath = Join-Path $PSScriptRoot "..\windows\Get-UbuntuIso.ps1"
        $expectedHash = "CC8A95CDE20F6CED61A322420DE00F10CC3C90CED545DAA46CB9C1A117F1D927"
        $fileName = "ubuntu-26.04.1-live-server-amd64.iso"
    }

    BeforeEach {
        Mock Invoke-WebRequest {
            Set-Content -LiteralPath $OutFile -Value "test ISO" -NoNewline
        }
        Mock Get-FileHash {
            [pscustomobject]@{ Hash = $expectedHash }
        }
    }

    It "downloads and verifies a missing ISO" {
        $destination = Join-Path $TestDrive "downloads-missing"

        $result = & $scriptPath `
            -Version "26.04.1" `
            -DestinationDirectory $destination

        $result.Version | Should -Be "26.04.1"
        $result.Path | Should -Be (Join-Path $destination $fileName)
        Test-Path -LiteralPath $result.Path | Should -BeTrue
        Should -Invoke Invoke-WebRequest -Times 1
    }

    It "reuses a verified ISO without downloading" {
        $destination = Join-Path $TestDrive "downloads-existing"
        New-Item -ItemType Directory -Path $destination | Out-Null
        Set-Content `
            -LiteralPath (Join-Path $destination $fileName) `
            -Value "existing" `
            -NoNewline

        $result = & $scriptPath `
            -Version "26.04.1" `
            -DestinationDirectory $destination

        $result.SHA256 | Should -Be $expectedHash.ToLowerInvariant()
        Should -Invoke Invoke-WebRequest -Times 0
    }

    It "refuses to overwrite a mismatched existing ISO" {
        $destination = Join-Path $TestDrive "downloads-mismatch"
        New-Item -ItemType Directory -Path $destination | Out-Null
        Set-Content `
            -LiteralPath (Join-Path $destination $fileName) `
            -Value "wrong" `
            -NoNewline
        Mock Get-FileHash {
            [pscustomobject]@{ Hash = "BAD" }
        }

        {
            & $scriptPath `
                -Version "26.04.1" `
                -DestinationDirectory $destination
        } | Should -Throw "*refusing to overwrite*"
        Should -Invoke Invoke-WebRequest -Times 0
    }
}
