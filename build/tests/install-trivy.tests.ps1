#!/usr/bin/env pwsh
# Copyright © NCode Group
# SPDX-License-Identifier: Apache-2.0

#requires -version 7
# Tests build/Install-Trivy.ps1: the pin it reads, the archive it picks for each platform, the hash it reads from the
# checksums file, the version it reads from a binary, how it installs, skips, replaces or refuses an archive, and the
# exit code it gives when run. The script is dot-sourced, which installs nothing, and no case uses the network: the
# cases that install stand in for Save-TrivyFile with a function that copies a local archive, and for Get-TrivyVersion
# with one that reads the fake binary's text, and the case that runs a copy of the script gives it a pin it refuses
# before it downloads anything.
[CmdletBinding()]
param()

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

$buildDirectory = Split-Path -Parent $PSScriptRoot
$repositoryRoot = Split-Path -Parent $buildDirectory
. (Join-Path $buildDirectory 'Install-Trivy.ps1')

$failures = 0

function Test-Case([string]$Name, [scriptblock]$Body) {
    try {
        & $Body
        Write-Host "PASS  $Name"
    }
    catch {
        $script:failures++
        Write-Host "FAIL  $Name"
        Write-Host "      $($_.Exception.Message)"
    }
}

function Assert-Equal($Actual, $Expected, [string]$What) {
    if ($Actual -ne $Expected) {
        throw "$What is '$Actual', expected '$Expected'"
    }
}

# The message of the error a script block throws, or an empty string when it throws none.
function Get-ErrorMessage([scriptblock]$Body) {
    try {
        & $Body | Out-Null
    }
    catch {
        return $_.Exception.Message
    }

    ''
}

function New-TestFolder {
    $path = Join-Path ([IO.Path]::GetTempPath()) "install-trivy-test-$([guid]::NewGuid().ToString('N'))"
    New-Item -ItemType Directory -Path $path | Out-Null
    $path
}

function Remove-TestFolder([string]$Path) {
    Remove-Item -LiteralPath $Path -Recurse -Force -ErrorAction SilentlyContinue
    if (Test-Path -LiteralPath $Path) {
        Write-Warning "The test couldn't delete $Path."
    }
}

# The names of the work folders Install-Trivy makes in the temporary folder, install-trivy-<32 hex digits>.
function Get-InstallerWorkFolder {
    Get-ChildItem -LiteralPath ([IO.Path]::GetTempPath()) -Directory -Filter 'install-trivy-*' |
        Where-Object { $_.Name -cmatch '^install-trivy-[0-9a-f]{32}\z' } |
        ForEach-Object { $_.Name }
}

$linux = [pscustomobject]@{ OS = 'Linux'; Architecture = 'X64' }
$windows = [pscustomobject]@{ OS = 'Windows'; Architecture = 'X64' }

# A folder that stands in for the repository and for a release: .trivy-version pins v0.77.0, and release/ holds the
# archive for Platform, whose binary's text is BinaryText, and a checksums file that gives the archive's hash, or
# Hash when it is set.
function New-FakeRelease([pscustomobject]$Platform, [string]$BinaryText = '0.77.0', [string]$Hash, [switch]$NoBinary) {
    $root = New-TestFolder
    Set-Content -LiteralPath (Join-Path $root '.trivy-version') -Value 'v0.77.0'
    $archive = Get-TrivyArchiveName '0.77.0' $Platform
    $content = Join-Path $root 'content'
    $release = Join-Path $root 'release'
    New-Item -ItemType Directory -Path $content, $release | Out-Null
    $binaryName = if ($archive.EndsWith('.zip')) { 'trivy.exe' } else { 'trivy' }
    $entry = if ($NoBinary) { 'README.md' } else { $binaryName }
    Set-Content -LiteralPath (Join-Path $content $entry) -Value $BinaryText -NoNewline
    if ($archive.EndsWith('.zip')) {
        Compress-Archive -LiteralPath (Join-Path $content $entry) -DestinationPath (Join-Path $release $archive)
    }
    else {
        tar -czf (Join-Path $release $archive) -C $content $entry
        if ($LASTEXITCODE -ne 0) {
            throw "tar couldn't make $archive"
        }
    }

    if (-not $Hash) {
        $Hash = (Get-FileHash -Algorithm SHA256 -LiteralPath (Join-Path $release $archive)).Hash.ToLowerInvariant()
    }

    $lines = @("$('0' * 64)  trivy_0.77.0_FreeBSD-64bit.tar.gz", "$Hash  $archive")
    Set-Content -LiteralPath (Join-Path $release 'trivy_0.77.0_checksums.txt') -Value $lines
    $root
}

# The script's own download and version probe, kept before the functions below stand in for them.
$realSaveTrivyFile = ${function:Save-TrivyFile}
$realGetTrivyVersion = ${function:Get-TrivyVersion}

# Stands in for the download: copies the release file the URI names from the fake release, and records each URI.
function Save-TrivyFile([string]$Uri, [string]$Path) {
    $script:downloads += $Uri
    Copy-Item -LiteralPath (Join-Path $script:fakeRoot 'release' ($Uri -split '/')[-1]) -Destination $Path
}

# Stands in for running the binary: the fake binary's text is the version it reports.
function Get-TrivyVersion([string]$Path) {
    (Get-Content -Raw -LiteralPath $Path).Trim()
}

Test-Case "the repository's pin is read" {
    $pin = Read-TrivyPin $repositoryRoot
    if ($pin -cnotmatch '^v[0-9]+\.[0-9]+\.[0-9]+\z') {
        throw "the pin is '$pin'"
    }
}

Test-Case 'a pin without a leading v is refused' {
    $root = New-TestFolder
    try {
        Set-Content -LiteralPath (Join-Path $root '.trivy-version') -Value '0.77.0'
        $message = Get-ErrorMessage { Read-TrivyPin $root }
        if (-not $message.Contains("holds '0.77.0'")) {
            throw "the error is '$message'"
        }
    }
    finally {
        Remove-TestFolder $root
    }
}

Test-Case 'each platform gets the archive Trivy publishes for it' {
    $expected = [ordered]@{
        'Linux/X64'   = 'trivy_0.77.0_Linux-64bit.tar.gz'
        'Linux/Arm64' = 'trivy_0.77.0_Linux-ARM64.tar.gz'
        'macOS/X64'   = 'trivy_0.77.0_macOS-64bit.tar.gz'
        'macOS/Arm64' = 'trivy_0.77.0_macOS-ARM64.tar.gz'
        'Windows/X64' = 'trivy_0.77.0_windows-64bit.zip'
    }
    foreach ($key in $expected.Keys) {
        $os, $architecture = $key -split '/'
        $platform = [pscustomobject]@{ OS = $os; Architecture = $architecture }
        Assert-Equal (Get-TrivyArchiveName '0.77.0' $platform) $expected[$key] "the archive for $key"
    }
}

Test-Case 'a platform without an archive is refused' {
    $platform = [pscustomobject]@{ OS = 'Windows'; Architecture = 'Arm64' }
    $message = Get-ErrorMessage { Get-TrivyArchiveName '0.77.0' $platform }
    if (-not $message.Contains('no release archive for Windows on Arm64')) {
        throw "the error is '$message'"
    }
}

Test-Case "the checksums file's line for the archive gives its hash" {
    $a = 'a' * 64
    $b = 'b' * 64
    $checksums = "$a  trivy_0.77.0_Linux-64bit.tar.gz.sig`n$b  trivy_0.77.0_Linux-64bit.tar.gz`n"
    Assert-Equal (Get-TrivyArchiveHash $checksums 'trivy_0.77.0_Linux-64bit.tar.gz') $b 'the hash'
}

Test-Case 'a checksums file without exactly one line for the archive is refused' {
    $a = 'a' * 64
    $none = Get-ErrorMessage { Get-TrivyArchiveHash "$a  trivy_0.77.0_macOS-64bit.tar.gz" 'trivy_0.77.0_Linux-64bit.tar.gz' }
    $two = Get-ErrorMessage { Get-TrivyArchiveHash "$a  x.tar.gz`n$a  x.tar.gz" 'x.tar.gz' }
    if (-not ($none.Contains('0 lines') -and $two.Contains('2 lines'))) {
        throw "the errors are '$none' and '$two'"
    }
}

Test-Case "a checksums file with CRLF line endings gives the archive's hash" {
    $a = 'a' * 64
    $b = 'b' * 64
    $checksums = "$a  trivy_0.77.0_Linux-64bit.tar.gz.sig`r`n$b  trivy_0.77.0_Linux-64bit.tar.gz`r`n"
    Assert-Equal (Get-TrivyArchiveHash $checksums 'trivy_0.77.0_Linux-64bit.tar.gz') $b 'the hash'
}

Test-Case 'a download sends no token' {
    function Invoke-WebRequest([string]$Uri, [string]$OutFile, [hashtable]$Headers, [int]$TimeoutSec, [int]$MaximumRetryCount, [int]$RetryIntervalSec) {
        if ($Headers -or $PSBoundParameters.ContainsKey('Authentication') -or $PSBoundParameters.ContainsKey('Token')) {
            throw 'the request sent a token'
        }
        Assert-Equal $Uri 'https://example.test/a.tar.gz' 'the URL'
        Assert-Equal $OutFile 'a.tar.gz' 'the file'
    }
    & $realSaveTrivyFile 'https://example.test/a.tar.gz' 'a.tar.gz'
}

if ($IsWindows) {
    Write-Host 'SKIP  the real version probe reads the version a runnable binary prints, on Windows'
}
else {
    Test-Case 'the real version probe reads the version a runnable binary prints' {
        $root = New-TestFolder
        try {
            $path = Join-Path $root 'trivy'
            Set-Content -LiteralPath $path -Value @('#!/bin/sh', 'echo "Version: 0.77.0"')
            chmod +x $path
            if ($LASTEXITCODE -ne 0) {
                throw "chmod couldn't make $path runnable"
            }
            Assert-Equal (& $realGetTrivyVersion $path) '0.77.0' 'the version'
        }
        finally {
            Remove-TestFolder $root
        }
    }
}

Test-Case "the real version probe gives null for a file that can't run" {
    $root = New-TestFolder
    try {
        # Text with no #! line, runnable by its mode outside Windows, as another platform's binary is: starting it
        # fails, which must read as no version instead of stopping the installer.
        $path = Join-Path $root 'trivy.exe'
        Set-Content -LiteralPath $path -Value 'not a program'
        if (-not $IsWindows) {
            chmod +x $path
            if ($LASTEXITCODE -ne 0) {
                throw "chmod couldn't make $path runnable"
            }
        }
        $version = & $realGetTrivyVersion $path
        if ($null -ne $version) {
            throw "the version is '$version'"
        }
    }
    finally {
        Remove-TestFolder $root
    }
}

Test-Case 'a tar.gz archive is checked and installed' {
    $script:fakeRoot = New-FakeRelease $linux
    $script:downloads = @()
    try {
        $destination = Join-Path $script:fakeRoot 'bin'
        $binary = Install-Trivy $script:fakeRoot $destination $linux
        Assert-Equal $binary (Join-Path $destination 'trivy') 'the path'
        Assert-Equal (Get-TrivyVersion $binary) '0.77.0' 'the version'
        $base = 'https://github.com/aquasecurity/trivy/releases/download/v0.77.0'
        Assert-Equal ($script:downloads -join ' ') "$base/trivy_0.77.0_Linux-64bit.tar.gz $base/trivy_0.77.0_checksums.txt" 'the downloads'
    }
    finally {
        Remove-TestFolder $script:fakeRoot
    }
}

Test-Case 'a zip archive is checked and installed on Windows' {
    $script:fakeRoot = New-FakeRelease $windows
    $script:downloads = @()
    try {
        $destination = Join-Path $script:fakeRoot 'bin'
        $binary = Install-Trivy $script:fakeRoot $destination $windows
        Assert-Equal $binary (Join-Path $destination 'trivy.exe') 'the path'
        Assert-Equal (Get-TrivyVersion $binary) '0.77.0' 'the version'
    }
    finally {
        Remove-TestFolder $script:fakeRoot
    }
}

Test-Case 'the pinned version already installed is not downloaded again' {
    $script:fakeRoot = New-FakeRelease $linux
    $script:downloads = @()
    try {
        $destination = Join-Path $script:fakeRoot 'bin'
        New-Item -ItemType Directory -Path $destination | Out-Null
        Set-Content -LiteralPath (Join-Path $destination 'trivy') -Value '0.77.0' -NoNewline
        Assert-Equal (Install-Trivy $script:fakeRoot $destination $linux) (Join-Path $destination 'trivy') 'the path'
        Assert-Equal $script:downloads.Count 0 'the number of downloads'
    }
    finally {
        Remove-TestFolder $script:fakeRoot
    }
}

Test-Case 'another version already installed is replaced' {
    $script:fakeRoot = New-FakeRelease $linux
    $script:downloads = @()
    try {
        $destination = Join-Path $script:fakeRoot 'bin'
        New-Item -ItemType Directory -Path $destination | Out-Null
        Set-Content -LiteralPath (Join-Path $destination 'trivy') -Value '0.1.0' -NoNewline
        $binary = Install-Trivy $script:fakeRoot $destination $linux
        Assert-Equal (Get-TrivyVersion $binary) '0.77.0' 'the version'
        Assert-Equal $script:downloads.Count 2 'the number of downloads'
    }
    finally {
        Remove-TestFolder $script:fakeRoot
    }
}

Test-Case 'an archive whose hash differs is refused and not installed' {
    $script:fakeRoot = New-FakeRelease $linux -Hash ('c' * 64)
    $script:downloads = @()
    try {
        $destination = Join-Path $script:fakeRoot 'bin'
        $before = @(Get-InstallerWorkFolder)
        $message = Get-ErrorMessage { Install-Trivy $script:fakeRoot $destination $linux }
        if (-not $message.Contains("but the release's checksums file gives $('c' * 64)")) {
            throw "the error is '$message'"
        }
        if (Test-Path -LiteralPath (Join-Path $destination 'trivy')) {
            throw 'the binary was installed'
        }
        $left = @(Get-InstallerWorkFolder | Where-Object { $before -notcontains $_ })
        if ($left.Count -ne 0) {
            throw "the work folder $($left -join ', ') was left behind"
        }
    }
    finally {
        Remove-TestFolder $script:fakeRoot
    }
}

Test-Case 'an archive without the binary is refused' {
    $script:fakeRoot = New-FakeRelease $linux -NoBinary
    $script:downloads = @()
    try {
        $message = Get-ErrorMessage { Install-Trivy $script:fakeRoot (Join-Path $script:fakeRoot 'bin') $linux }
        if (-not $message.Contains('holds no trivy')) {
            throw "the error is '$message'"
        }
    }
    finally {
        Remove-TestFolder $script:fakeRoot
    }
}

Test-Case 'a binary that reports another version once installed is refused' {
    $script:fakeRoot = New-FakeRelease $linux -BinaryText '0.76.0'
    $script:downloads = @()
    try {
        $message = Get-ErrorMessage { Install-Trivy $script:fakeRoot (Join-Path $script:fakeRoot 'bin') $linux }
        if (-not $message.Contains("reports version '0.76.0', not 0.77.0")) {
            throw "the error is '$message'"
        }
    }
    finally {
        Remove-TestFolder $script:fakeRoot
    }
}

Test-Case "an archive tar can't extract is refused" {
    $script:fakeRoot = New-FakeRelease $linux
    $script:downloads = @()
    try {
        # The checksums file gives the damaged archive's own hash, so only tar can refuse it.
        $release = Join-Path $script:fakeRoot 'release'
        $archive = Join-Path $release 'trivy_0.77.0_Linux-64bit.tar.gz'
        Set-Content -LiteralPath $archive -Value 'not a gzip archive' -NoNewline
        $hash = (Get-FileHash -Algorithm SHA256 -LiteralPath $archive).Hash.ToLowerInvariant()
        $line = "$hash  trivy_0.77.0_Linux-64bit.tar.gz"
        Set-Content -LiteralPath (Join-Path $release 'trivy_0.77.0_checksums.txt') -Value $line
        $message = Get-ErrorMessage { Install-Trivy $script:fakeRoot (Join-Path $script:fakeRoot 'bin') $linux }
        if (-not $message.Contains("tar couldn't extract trivy_0.77.0_Linux-64bit.tar.gz")) {
            throw "the error is '$message'"
        }
    }
    finally {
        Remove-TestFolder $script:fakeRoot
    }
}

Test-Case 'the script run with a bad pin exits 1 with its message' {
    $root = New-TestFolder
    try {
        $build = Join-Path $root 'build'
        New-Item -ItemType Directory -Path $build | Out-Null
        Copy-Item -LiteralPath (Join-Path $buildDirectory 'Install-Trivy.ps1') -Destination $build
        Set-Content -LiteralPath (Join-Path $root '.trivy-version') -Value 'latest'
        $copy = Join-Path $build 'Install-Trivy.ps1'
        $output = @(pwsh -NoProfile -NonInteractive -File $copy -Destination (Join-Path $root 'bin') 2>&1)
        $code = $LASTEXITCODE
        $text = (($output | ForEach-Object { "$_" }) -join ' ') -replace '\s+', ' '
        Assert-Equal $code 1 'the exit code'
        if (-not $text.Contains("Install-Trivy: .trivy-version holds 'latest'")) {
            throw "the output is '$text'"
        }
        if (Test-Path -LiteralPath (Join-Path $root 'bin')) {
            throw 'the script made its destination'
        }
    }
    finally {
        Remove-TestFolder $root
    }
}

if ($failures -ne 0) {
    Write-Host "install-trivy: $failures test(s) FAILED"
    exit 1
}
Write-Host 'install-trivy: all tests passed'
exit 0
