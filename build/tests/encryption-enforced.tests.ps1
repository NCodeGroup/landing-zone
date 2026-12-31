#!/usr/bin/env pwsh
# Copyright © NCode Group
# SPDX-License-Identifier: Apache-2.0

#requires -version 7
# Tests build/Test-EncryptionEnforced.ps1: a root passes only when `enforced = true` is inside both the state block and
# the plan block of its encryption block, and the failure names the root.
[CmdletBinding()]
param()

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

$script = Join-Path (Split-Path -Parent $PSScriptRoot) 'Test-EncryptionEnforced.ps1'
$base = Join-Path ([System.IO.Path]::GetTempPath()) "encryption-enforced-$([guid]::NewGuid().ToString('N'))"
$failures = 0

function Get-Encryption([string]$State, [string]$Plan) {
    @"
terraform {
  encryption {
    key_provider "pbkdf2" "key" {
      passphrase = var.passphrase
    }
    state {
$State
    }
    plan {
$Plan
    }
  }
}
"@
}

# name, expected exit code, text the output must hold, the root's main.tf (null for no root at all)
function Test-Case([string]$Name, [int]$Expected, [string]$Output, [AllowNull()][object]$Main) {
    $live = Join-Path $base ([guid]::NewGuid().ToString('N'))
    $null = New-Item -ItemType Directory -Force -Path $live
    if ($null -ne $Main) {
        $dir = Join-Path $live 'bootstrap'
        $null = New-Item -ItemType Directory -Force -Path $dir
        Set-Content -LiteralPath (Join-Path $dir 'main.tf') -Value $Main -NoNewline
    }

    $out = & pwsh -NoProfile -File $script -Live $live 2>&1 | Out-String
    $actual = $LASTEXITCODE
    $problem = ''
    if ($actual -ne $Expected) { $problem = "exit $actual, expected $Expected" }
    elseif (-not $out.Contains($Output)) { $problem = "the output lacks '$Output'" }

    if ($problem -eq '') { Write-Host "PASS  $Name" }
    else {
        Write-Host "FAIL  ${Name}: $problem"
        Write-Host $out
        $script:failures++
    }
}

try {
    $on = '      enforced = true'
    $off = '      enforced = false'
    Test-Case 'state and plan enforced' 0 '' (Get-Encryption $on $on)
    Test-Case 'neither enforced' 1 'live/bootstrap must set enforced = true in its encryption block''s state and plan block' (Get-Encryption $off $off)
    Test-Case 'state only' 1 'plan block' (Get-Encryption $on $off)
    Test-Case 'plan only' 1 'state block' (Get-Encryption $off $on)
    Test-Case 'two lines in the state block alone' 1 'plan block' (Get-Encryption "$on`n$on" $off)
    Test-Case 'a comment is not enforcement' 1 'state and plan block' (Get-Encryption '      # enforced = true' '      // enforced = true')
    Test-Case 'a key provider is not enforcement' 1 'state and plan block' ((Get-Encryption $off $off).Replace('passphrase = var.passphrase', 'enforced = true'))
    Test-Case 'a root without an encryption block' 1 'state and plan block' "terraform {`n  required_version = `"1.12.0`"`n}`n"
    Test-Case 'no root under live' 0 'No root under live/' $null
}
finally {
    Remove-Item -LiteralPath $base -Recurse -Force -ErrorAction SilentlyContinue
}

if ($failures -gt 0) {
    Write-Host "$failures test(s) failed."
    exit 1
}
Write-Host 'All tests passed.'
