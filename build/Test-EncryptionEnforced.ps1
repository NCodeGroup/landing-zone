#!/usr/bin/env pwsh
# Copyright © NCode Group
# SPDX-License-Identifier: Apache-2.0

#requires -version 7
# Fails when a root under live/ doesn't enforce encryption of both its state and its plans: Identity ADR-1132 has each
# root's `encryption` block set `enforced = true` inside its `state` block and inside its `plan` block, so OpenTofu
# refuses to write either unencrypted. It reads each root's top-level .tf files, drops comments and string contents,
# and looks inside the blocks themselves, so an `enforced = true` in a key provider or in a comment counts for nothing.
# A repository with no root under live/ has nothing to check and passes; the first root added is checked from then on.
[CmdletBinding()]
param(
    [string]$Live = (Join-Path (Split-Path -Parent $PSScriptRoot) 'live')
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

# Replaces comments and the inside of quoted strings with spaces, keeping every brace that structures the file.
function Remove-CommentAndString([string]$Text) {
    $out = [System.Text.StringBuilder]::new($Text.Length)
    $i = 0
    while ($i -lt $Text.Length) {
        $c = $Text[$i]
        $next = if ($i + 1 -lt $Text.Length) { $Text[$i + 1] } else { [char]0 }
        if ($c -eq '#' -or ($c -eq '/' -and $next -eq '/')) {
            while ($i -lt $Text.Length -and $Text[$i] -ne "`n") { $i++ }
        }
        elseif ($c -eq '/' -and $next -eq '*') {
            $end = $Text.IndexOf('*/', $i + 2)
            $i = if ($end -lt 0) { $Text.Length } else { $end + 2 }
        }
        elseif ($c -eq '"') {
            $null = $out.Append('"')
            $i++
            while ($i -lt $Text.Length -and $Text[$i] -ne '"') {
                if ($Text[$i] -eq '\') { $i++ }
                $i++
            }
            $null = $out.Append('"')
            $i++
        }
        else {
            $null = $out.Append($c)
            $i++
        }
    }
    $out.ToString()
}

# The body of each block of the given type directly in Text, one level deep: the text between its braces.
function Get-Block([string]$Text, [string]$Type) {
    $depth = 0
    $i = 0
    while ($i -lt $Text.Length) {
        if ($depth -eq 0 -and $Text.Substring($i) -match "^$Type\s*\{") {
            $start = $i + $Matches[0].Length
            $level = 1
            $j = $start
            while ($j -lt $Text.Length -and $level -gt 0) {
                if ($Text[$j] -eq '{') { $level++ }
                elseif ($Text[$j] -eq '}') { $level-- }
                $j++
            }
            $Text.Substring($start, $j - 1 - $start)
            $i = $j
            continue
        }
        if ($Text[$i] -eq '{') { $depth++ }
        elseif ($Text[$i] -eq '}') { $depth-- }
        $i++
    }
}

# True when Text, outside any nested block, has `enforced = true`.
function Test-Enforced([string]$Text) {
    $depth = 0
    $top = [System.Text.StringBuilder]::new()
    foreach ($c in $Text.ToCharArray()) {
        if ($c -eq '{') { $depth++ }
        elseif ($c -eq '}') { $depth-- }
        elseif ($depth -eq 0) { $null = $top.Append($c) }
    }
    $top.ToString() -match '(?m)^\s*enforced\s*=\s*true\s*$'
}

function Test-Root([string]$Dir) {
    $text = ''
    foreach ($file in Get-ChildItem -LiteralPath $Dir -Filter '*.tf' -File) {
        $text += (Remove-CommentAndString (Get-Content -Raw -LiteralPath $file.FullName)) + "`n"
    }

    $missing = foreach ($name in 'state', 'plan') {
        $enforced = $false
        foreach ($terraform in Get-Block $text 'terraform') {
            foreach ($encryption in Get-Block $terraform 'encryption') {
                foreach ($block in Get-Block $encryption $name) {
                    if (Test-Enforced $block) { $enforced = $true }
                }
            }
        }
        if (-not $enforced) { $name }
    }
    @($missing)
}

$failed = $false
$roots = @(Get-ChildItem -LiteralPath $Live -Directory -ErrorAction SilentlyContinue)
foreach ($root in $roots) {
    $missing = @(Test-Root $root.FullName)
    if ($missing.Count -gt 0) {
        $name = "live/$($root.Name)"
        Write-Host "::error::$name must set enforced = true in its encryption block's $($missing -join ' and ') block"
        $failed = $true
    }
}

if ($roots.Count -eq 0) {
    Write-Host 'No root under live/ yet, so there is no encryption to check.'
}

exit ([int]$failed)
