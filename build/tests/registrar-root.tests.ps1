#!/usr/bin/env pwsh
# Copyright © NCode Group
# SPDX-License-Identifier: Apache-2.0

#requires -version 7
# Tests the settings of live/registrar that its `tofu test` cases can't reach: a mocked plan reads no `terraform` block,
# so it holds neither the encryption block nor the backend, and it carries no resource's `prevent_destroy`. This script
# reads live/registrar's versions.tf, providers.tf and main.tf and live/bootstrap's main.tf, without their comment
# lines, and fails when the state or the plan block lacks the aws_kms method or `enforced = true`; when the backend or
# the key provider names another bucket, key alias or role than live/bootstrap creates; when the backend's key isn't
# registrar's own; when the domains' nameservers lack `prevent_destroy = true`, or a DS record has it; or when
# providers.tf lacks the porkbun provider.
[CmdletBinding()]
param()

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

$live = Join-Path (Split-Path -Parent (Split-Path -Parent $PSScriptRoot)) 'live'
$failures = 0

# The text of a .tf file, without its comment lines.
function Get-Tf([string]$Root, [string]$Name) {
    (Get-Content -Raw -LiteralPath (Join-Path $live $Root $Name)) -replace '(?m)^[ \t]*(#|//).*$', ''
}

# The body of each block in Text whose header matches the pattern: the text between its braces.
function Get-Block([string]$Text, [string]$Header) {
    foreach ($m in [regex]::Matches($Text, "(?m)^[ \t]*${Header}[ \t]*\{")) {
        $start = $m.Index + $m.Length
        $level = 1
        $j = $start
        while ($j -lt $Text.Length -and $level -gt 0) {
            if ($Text[$j] -eq '{') { $level++ }
            elseif ($Text[$j] -eq '}') { $level-- }
            $j++
        }
        $Text.Substring($start, $j - 1 - $start)
    }
}

# True when Text, outside any nested block, has a line that matches the pattern. Braces inside a quoted string, such as
# an interpolation's, open no block.
function Test-Line([AllowNull()][string]$Text, [string]$Line) {
    if ($null -eq $Text) { return $false }
    $depth = 0
    $quoted = $false
    $top = [System.Text.StringBuilder]::new()
    foreach ($c in $Text.ToCharArray()) {
        if ($c -eq '"') { $quoted = -not $quoted }
        if ($quoted -or $c -eq '"') { if ($depth -eq 0) { $null = $top.Append($c) } }
        elseif ($c -eq '{') { $depth++ }
        elseif ($c -eq '}') { $depth-- }
        elseif ($depth -eq 0) { $null = $top.Append($c) }
    }
    $top.ToString() -match "(?m)^[ \t]*${Line}[ \t]*$"
}

function Test-Case([string]$Name, [bool]$Ok) {
    if ($Ok) { Write-Host "PASS  $Name" }
    else {
        Write-Host "FAIL  $Name"
        $script:failures++
    }
}

$versions = Get-Tf 'registrar' 'versions.tf'
$providers = Get-Tf 'registrar' 'providers.tf'
$main = Get-Tf 'registrar' 'main.tf'
$bootstrap = Get-Tf 'bootstrap' 'main.tf'

$terraform = @(Get-Block $versions 'terraform')[0]
$encryption = @(Get-Block $terraform 'encryption')[0]
$backend = @(Get-Block $terraform 'backend "s3"')[0]
$kms = @(Get-Block $encryption 'key_provider "aws_kms" "audit"')[0]
$locals = @(Get-Block $main 'locals')[0]
$bootstrapLocals = @(Get-Block $bootstrap 'locals')[0]

Test-Case 'the aws_kms key provider names the key by local.state_key_alias' (Test-Line $kms 'kms_key_id[ \t]*=[ \t]*"arn:aws:kms:\$\{var\.aws_region\}:\$\{var\.audit_account_id\}:\$\{local\.state_key_alias\}"')
Test-Case 'the aes_gcm audit method takes the aws_kms key provider' (Test-Line @(Get-Block $encryption 'method "aes_gcm" "audit"')[0] 'keys[ \t]*=[ \t]*key_provider\.aws_kms\.audit')
foreach ($name in 'state', 'plan') {
    $block = @(Get-Block $encryption $name)[0]
    Test-Case "the $name block's method is aes_gcm.audit" (Test-Line $block 'method[ \t]*=[ \t]*method\.aes_gcm\.audit')
    Test-Case "the $name block sets enforced = true" (Test-Line $block 'enforced[ \t]*=[ \t]*true')
}
Test-Case 'the backend names the bucket by local.state_bucket_prefix' (Test-Line $backend 'bucket[ \t]*=[ \t]*"\$\{local\.state_bucket_prefix\}-\$\{var\.audit_account_id\}"')
Test-Case 'the backend keeps the state under registrar/terraform.tfstate' (Test-Line $backend 'key[ \t]*=[ \t]*"registrar/terraform\.tfstate"')
foreach ($name in 'audit_access_role', 'state_bucket_prefix', 'state_key_alias') {
    $value = [regex]::Match($bootstrapLocals, "(?m)^[ \t]*${name}[ \t]*=[ \t]*(""[^""]*"")").Groups[1].Value
    Test-Case "local.$name matches live/bootstrap's" ($value -and (Test-Line $locals "${name}[ \t]*=[ \t]*$([regex]::Escape($value))"))
}

$nameservers = @(Get-Block @(Get-Block $main 'resource "porkbun_nameservers" "this"')[0] 'lifecycle')[0]
Test-Case 'resource "porkbun_nameservers" "this" sets prevent_destroy = true' (Test-Line $nameservers 'prevent_destroy[ \t]*=[ \t]*true')
$ds = @(Get-Block $main 'resource "porkbun_dnssec_record" "this"')
Test-Case 'resource "porkbun_dnssec_record" "this" sets no prevent_destroy' ($ds.Count -eq 1 -and $ds[0] -notmatch 'prevent_destroy')
Test-Case 'providers.tf has the porkbun provider' (@(Get-Block $providers 'provider "porkbun"').Count -eq 1)

if ($failures -gt 0) {
    Write-Host "$failures test(s) failed."
    exit 1
}
Write-Host 'All tests passed.'
