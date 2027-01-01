#!/usr/bin/env pwsh
# Copyright © NCode Group
# SPDX-License-Identifier: Apache-2.0

#requires -version 7
<#
.SYNOPSIS
    Installs the Trivy release `.trivy-version` pins for this machine's platform and prints the path of its binary.
.DESCRIPTION
    Downloads the release's archive for this machine's platform and the release's checksums file from Trivy's GitHub
    release, without a token, checks the archive's SHA-256 against its line of the checksums file, and extracts the
    `trivy` binary into -Destination, as the `validate` workflow's `Install Trivy` step does. The default destination is
    `trivy/<version>` in the user's local application data folder, such as `~/.local/share/trivy/<version>` on Linux, so
    every worktree of the repository shares one install.

    When -Destination already holds the pinned version, it downloads nothing. It puts nothing on `PATH`: its one output
    is the binary's full path, so a caller runs `$trivy = ./build/Install-Trivy.ps1` and then `& $trivy config ...`. It
    throws, and exits 1 when run as a script, when the pin can't be read, the platform has no release archive, a
    download fails, the checksums file has no single line for the archive, or the hash or the installed version
    differs. Dot-sourced, as `build/tests/install-trivy.tests.ps1` does, it only defines its functions.
.EXAMPLE
    $trivy = ./build/Install-Trivy.ps1
    & $trivy config --skip-check-update --tf-exclude-downloaded-modules --misconfig-scanners terraform --exit-code 1 .
#>

[CmdletBinding()]
param([string]$Destination)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

# The version .trivy-version pins, such as v0.77.0; it throws when the pin isn't a stable version with a leading v.
# It doesn't reuse Read-ToolPin of build/Get-ToolPinUpdate.ps1, which refuses only an empty pin: the release's URL
# needs that leading v, and this script stands alone, dot-sourcing no other script.
function Read-TrivyPin([string]$Root) {
    $version = "$(Get-Content -Raw -LiteralPath (Join-Path $Root '.trivy-version'))".Trim()
    if ($version -cnotmatch '^v[0-9]+\.[0-9]+\.[0-9]+\z') {
        throw ".trivy-version holds '$version', not a version such as v0.77.0"
    }

    $version
}

# This machine's operating system, Linux, macOS or Windows, and architecture, such as X64 or Arm64.
function Get-TrivyPlatform {
    $os = if ($IsWindows) { 'Windows' } elseif ($IsMacOS) { 'macOS' } elseif ($IsLinux) { 'Linux' } else { 'Unknown' }
    [pscustomobject]@{ OS = $os; Architecture = "$([Runtime.InteropServices.RuntimeInformation]::OSArchitecture)" }
}

# The name of the release archive for a platform, such as trivy_0.77.0_Linux-64bit.tar.gz for version 0.77.0.
function Get-TrivyArchiveName([string]$Number, [pscustomobject]$Platform) {
    $suffix = switch ("$($Platform.OS)/$($Platform.Architecture)") {
        'Linux/X64' { 'Linux-64bit.tar.gz' }
        'Linux/Arm64' { 'Linux-ARM64.tar.gz' }
        'macOS/X64' { 'macOS-64bit.tar.gz' }
        'macOS/Arm64' { 'macOS-ARM64.tar.gz' }
        'Windows/X64' { 'windows-64bit.zip' }
        default { throw "Trivy publishes no release archive for $($Platform.OS) on $($Platform.Architecture)" }
    }

    "trivy_${Number}_$suffix"
}

# The SHA-256 the checksums file gives for an archive; it throws unless exactly one line names the archive.
function Get-TrivyArchiveHash([string]$Checksums, [string]$Archive) {
    $hashes = @(foreach ($line in ($Checksums -split '\r?\n')) {
            $match = [regex]::Match($line, '^([0-9a-fA-F]{64})  (\S+)\z')
            if ($match.Success -and $match.Groups[2].Value -ceq $Archive) {
                $match.Groups[1].Value
            }
        })
    if ($hashes.Count -ne 1) {
        throw "the checksums file has $($hashes.Count) lines for $Archive, not one"
    }

    $hashes[0]
}

# The version a trivy binary reports, such as 0.77.0, or null when it doesn't run or reports none.
function Get-TrivyVersion([string]$Path) {
    $PSNativeCommandUseErrorActionPreference = $false
    try {
        $output = @(& $Path --version 2>$null)
        $exitCode = $LASTEXITCODE
    }
    catch {
        # A file that can't run, such as another platform's binary or a damaged one, throws instead of exiting.
        return $null
    }

    if ($exitCode -ne 0) {
        return $null
    }

    foreach ($line in $output) {
        $match = [regex]::Match("$line", '^Version: (\S+)')
        if ($match.Success) {
            return $match.Groups[1].Value
        }
    }

    $null
}

# Downloads one file of the release without a token: aquasecurity's IP allow list can refuse a GitHub token, and its
# public release assets need none. The fixed five-second wait between its three retries is deliberate: a backoff
# gains little for two requests. Invoke-WebRequest retries a 4xx answer too, so a pin with no release fails after
# about fifteen seconds.
function Save-TrivyFile([string]$Uri, [string]$Path) {
    Invoke-WebRequest -Uri $Uri -OutFile $Path -TimeoutSec 300 -MaximumRetryCount 3 -RetryIntervalSec 5
}

# Installs the pinned Trivy into Destination, unless it is there already, and returns the binary's full path.
function Install-Trivy([string]$Root, [string]$Destination, [pscustomobject]$Platform) {
    $version = Read-TrivyPin $Root
    $number = $version.Substring(1)
    $archive = Get-TrivyArchiveName $number $Platform
    if (-not $Destination) {
        $data = [Environment]::GetFolderPath('LocalApplicationData')
        if (-not $data) {
            throw 'this machine has no local application data folder; pass -Destination'
        }

        $Destination = Join-Path $data 'trivy' $version
    }

    $Destination = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($Destination)

    $binaryName = if ($archive.EndsWith('.zip')) { 'trivy.exe' } else { 'trivy' }
    $binary = Join-Path $Destination $binaryName
    if ((Test-Path -LiteralPath $binary -PathType Leaf) -and (Get-TrivyVersion $binary) -ceq $number) {
        Write-Host "Trivy $version is installed at $binary."
        return $binary
    }

    $work = Join-Path ([IO.Path]::GetTempPath()) "install-trivy-$([guid]::NewGuid().ToString('N'))"
    New-Item -ItemType Directory -Path $work | Out-Null
    try {
        $base = "https://github.com/aquasecurity/trivy/releases/download/$version"
        $checksums = "trivy_${number}_checksums.txt"
        Write-Host "Downloading $archive and $checksums from $base."
        Save-TrivyFile "$base/$archive" (Join-Path $work $archive)
        Save-TrivyFile "$base/$checksums" (Join-Path $work $checksums)
        # Decoded as strict UTF-8, so a damaged checksums file fails here instead of being read with replacement
        # characters. $work is an absolute path, which a .NET method needs.
        $checksumsPath = Join-Path $work $checksums
        $checksumsText = [Text.UTF8Encoding]::new($false, $true).GetString([IO.File]::ReadAllBytes($checksumsPath))
        $expected = Get-TrivyArchiveHash $checksumsText $archive
        $actual = (Get-FileHash -Algorithm SHA256 -LiteralPath (Join-Path $work $archive)).Hash
        if ($actual -ne $expected) {
            throw "$archive has SHA-256 $actual, but the release's checksums file gives $expected"
        }

        $extracted = Join-Path $work 'extracted'
        New-Item -ItemType Directory -Path $extracted | Out-Null
        if ($archive.EndsWith('.zip')) {
            Expand-Archive -LiteralPath (Join-Path $work $archive) -DestinationPath $extracted
        }
        else {
            tar -xzf (Join-Path $work $archive) -C $extracted
            if ($LASTEXITCODE -ne 0) {
                throw "tar couldn't extract $archive (exit code $LASTEXITCODE)"
            }
        }

        $source = Join-Path $extracted $binaryName
        if (-not (Test-Path -LiteralPath $source -PathType Leaf)) {
            throw "$archive holds no $binaryName"
        }

        New-Item -ItemType Directory -Path $Destination -Force | Out-Null
        Move-Item -LiteralPath $source -Destination $binary -Force
    }
    finally {
        Remove-Item -LiteralPath $work -Recurse -Force -ErrorAction SilentlyContinue
        if (Test-Path -LiteralPath $work) {
            Write-Warning "Install-Trivy could not delete its work folder $work."
        }
    }

    $installed = Get-TrivyVersion $binary
    if ($installed -cne $number) {
        throw "the installed $binary reports version '$installed', not $number"
    }

    Write-Host "Installed Trivy $version at $binary."
    $binary
}

if ($MyInvocation.InvocationName -eq '.') { return }

try {
    Install-Trivy -Root (Split-Path -Parent $PSScriptRoot) -Destination $Destination -Platform (Get-TrivyPlatform)
}
catch {
    Write-Error -ErrorAction Continue "Install-Trivy: $($_.Exception.Message)"
    exit 1
}
exit 0
