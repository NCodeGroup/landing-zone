#!/usr/bin/env pwsh
# Copyright © NCode Group
# SPDX-License-Identifier: Apache-2.0

#requires -version 7
<#
.SYNOPSIS
    Reports each tool pin that no Dependabot ecosystem reads and that is behind its upstream release.
.DESCRIPTION
    Reads the pins of OpenTofu (`.opentofu-version`), terraform-docs (`.terraform-docs-version`) and Trivy
    (`.trivy-version`), and each tool's GitHub releases through `gh api`, or without a token when an IP allow list
    refuses the job's token, as aquasecurity's does from a GitHub-hosted runner. A pin is behind when upstream has a
    newer stable release that is at least -CooldownDays old, three by default, the cooldown `.github/dependabot.yml`
    waits (the template's ADR-0009). Gitleaks is left out: Dependabot's pre-commit ecosystem moves its pin in
    `.pre-commit-config.yaml`.

    It prints one line per tool, writes a table to the job summary when `GITHUB_STEP_SUMMARY` is set, and writes a
    workflow warning for each pin that is behind and each release list it can't read. It exits 0 either way, so the
    weekly `tool-pins` workflow never marks `main` broken when upstream releases. It is PowerShell, not Node.js, because
    it is glue around `gh api` and the pin files, and the repository's other scripts are PowerShell (ADR-0021 of the
    template). Dot-sourced, as
    `build/tests/tool-pins.tests.ps1` does, it only defines its functions.
.EXAMPLE
    pwsh -NoProfile -File build/Get-ToolPinUpdate.ps1
#>

[CmdletBinding()]
param([int]$CooldownDays = 3)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

# The version a pin file holds, without white space around it; it throws when the file is empty.
function Read-ToolPin([string]$Root, [string]$File) {
    $version = "$(Get-Content -Raw -LiteralPath (Join-Path $Root $File))".Trim()
    if (-not $version) {
        throw "$File is empty"
    }

    $version
}

# The pins Dependabot can't read, each with the GitHub repository that releases the tool.
function Get-ToolPin([string]$Root) {
    [pscustomobject]@{ Name = 'OpenTofu'; Repository = 'opentofu/opentofu'; Pinned = (Read-ToolPin $Root '.opentofu-version'); Source = '.opentofu-version' }
    [pscustomobject]@{ Name = 'terraform-docs'; Repository = 'terraform-docs/terraform-docs'; Pinned = (Read-ToolPin $Root '.terraform-docs-version'); Source = '.terraform-docs-version' }
    [pscustomobject]@{ Name = 'Trivy'; Repository = 'aquasecurity/trivy'; Pinned = (Read-ToolPin $Root '.trivy-version'); Source = '.trivy-version' }
}

# A stable version, with or without a leading v, or null for anything else, such as a prerelease.
function ConvertTo-StableVersion([string]$Tag) {
    $match = [regex]::Match($Tag, '^v?([0-9]+)\.([0-9]+)\.([0-9]+)\z')
    if (-not $match.Success) {
        return $null
    }

    [version]::new([int]$match.Groups[1].Value, [int]$match.Groups[2].Value, [int]$match.Groups[3].Value)
}

# The newest stable release published at least CooldownDays before Now, or null when there is none.
function Select-NewestRelease([object[]]$Releases, [datetimeoffset]$Now, [int]$CooldownDays) {
    $cutoff = $Now.AddDays(-$CooldownDays)
    $newest = $null
    foreach ($release in $Releases) {
        if ($release.draft -or $release.prerelease -or -not $release.published_at) {
            continue
        }

        $version = ConvertTo-StableVersion $release.tag_name
        if ($null -eq $version -or [datetimeoffset]$release.published_at -gt $cutoff) {
            continue
        }

        if ($null -eq $newest -or $version -gt $newest.Version) {
            $newest = [pscustomobject]@{ Tag = $release.tag_name; Version = $version }
        }
    }

    $newest
}

# Compares one pin with its newest release: Current, Behind, or Unknown when either can't be read as a version.
function Compare-ToolPin([pscustomobject]$Pin, [object]$Newest) {
    $pinned = ConvertTo-StableVersion $Pin.Pinned
    $state = if ($null -eq $Newest -or $null -eq $pinned) { 'Unknown' } elseif ($Newest.Version -gt $pinned) { 'Behind' } else { 'Current' }
    [pscustomobject]@{
        Name   = $Pin.Name
        Pinned = $Pin.Pinned
        Newest = if ($null -eq $Newest) { '' } else { $Newest.Tag }
        Source = $Pin.Source
        State  = $state
    }
}

# Reads a repository's newest releases through gh api, with the job's token. An organization whose IP allow list
# refuses that token, as aquasecurity's refuses a GitHub-hosted runner's, answers 403, so a list gh api can't read is
# read again without a token, as anyone may read a public repository's, under the lower unauthenticated rate limit.
# ConvertFrom-Json reads each published_at as a UTC DateTime, which Select-NewestRelease casts to a DateTimeOffset, so
# the script runs on every PowerShell 7: its -DateKind parameter, which would keep the date a string, needs 7.5.
# The endpoint lists releases newest first, and one page of 50 is far more than the cooldown's days of releases.
function Get-GitHubRelease([string]$Repository) {
    $PSNativeCommandUseErrorActionPreference = $false
    $json = gh api "repos/$Repository/releases?per_page=50"
    if ($LASTEXITCODE -eq 0) {
        return @($json | ConvertFrom-Json)
    }

    $exitCode = $LASTEXITCODE
    Write-Host "gh api repos/$Repository/releases failed with exit code $exitCode; reading them without a token."
    $headers = @{ Accept = 'application/vnd.github+json'; 'X-GitHub-Api-Version' = '2022-11-28' }
    try {
        $response = Invoke-WebRequest -Uri "https://api.github.com/repos/$Repository/releases?per_page=50" -Headers $headers -TimeoutSec 60
    }
    catch {
        throw "gh api repos/$Repository/releases failed with exit code $exitCode, and reading them without a token failed: $($_.Exception.Message)"
    }

    @($response.Content | ConvertFrom-Json)
}

function Invoke-ToolPinCheck([string]$Root, [int]$CooldownDays) {
    $now = [datetimeoffset]::UtcNow
    $results = foreach ($pin in (Get-ToolPin $Root)) {
        try {
            $newest = Select-NewestRelease (Get-GitHubRelease $pin.Repository) $now $CooldownDays
            Compare-ToolPin $pin $newest
        }
        catch {
            $message = ($_.Exception.Message -replace '%', '%25' -replace "`r", '%0D' -replace "`n", '%0A')
            Write-Host "::warning title=Tool pin not checked::$($pin.Name): $message"
            Compare-ToolPin $pin $null
        }
    }

    foreach ($result in $results) {
        Write-Host "$($result.Name): pinned $($result.Pinned), newest $($result.Newest), $($result.State)"
        if ($result.State -eq 'Behind') {
            Write-Host "::warning title=Tool pin behind::$($result.Name) is pinned at $($result.Pinned) in $($result.Source); upstream released $($result.Newest) at least $CooldownDays days ago."
        }
    }

    if ($env:GITHUB_STEP_SUMMARY) {
        $lines = @('| Tool | Pinned | Newest past the cooldown | Pinned in | State |', '| --- | --- | --- | --- | --- |')
        $lines += foreach ($result in $results) {
            "| $($result.Name) | $($result.Pinned) | $($result.Newest) | ``$($result.Source)`` | $($result.State) |"
        }
        Add-Content -LiteralPath $env:GITHUB_STEP_SUMMARY -Value $lines
    }
}

if ($MyInvocation.InvocationName -eq '.') { return }

Invoke-ToolPinCheck -Root (Split-Path -Parent $PSScriptRoot) -CooldownDays $CooldownDays
exit 0
