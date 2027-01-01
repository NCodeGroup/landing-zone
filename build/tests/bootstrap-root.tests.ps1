#!/usr/bin/env pwsh
# Copyright © NCode Group
# SPDX-License-Identifier: Apache-2.0

#requires -version 7
# Tests the settings of live/bootstrap that its `tofu test` cases can't reach: a mocked plan reads no `terraform`
# block, so it holds neither the encryption block's methods and key providers nor the backend, and it carries neither a
# resource's `prevent_destroy` nor a provider's default tags. This script reads versions.tf, providers.tf and main.tf,
# without their comment lines, and fails when the state or the plan block lacks the aws_kms method as its primary, the
# pbkdf2 method as its fallback or `enforced = true`; when the aws_kms key provider or the backend names another key
# alias or bucket than main.tf creates; when a resource that holds the organization, a member account, the state, the
# organization trail or the administrators' sign-in lacks `prevent_destroy = true`; or when a provider lacks the
# default tags.
[CmdletBinding()]
param()

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

$root = Join-Path (Split-Path -Parent (Split-Path -Parent $PSScriptRoot)) 'live/bootstrap'
$failures = 0

# The text of a .tf file of the root, without its comment lines.
function Get-Tf([string]$Name) {
    (Get-Content -Raw -LiteralPath (Join-Path $root $Name)) -replace '(?m)^[ \t]*(#|//).*$', ''
}

# The body of each block in Text whose header matches the pattern: the text between its braces.
function Get-Block([string]$Text, [string]$Header) {
    foreach ($m in [regex]::Matches($Text, "(?m)^[ \t]*$Header[ \t]*\{")) {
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
    $top.ToString() -match "(?m)^[ \t]*$Line[ \t]*$"
}

function Test-Case([string]$Name, [bool]$Ok) {
    if ($Ok) { Write-Host "PASS  $Name" }
    else {
        Write-Host "FAIL  $Name"
        $script:failures++
    }
}

$versions = Get-Tf 'versions.tf'
$providers = Get-Tf 'providers.tf'
$main = Get-Tf 'main.tf'

$terraform = @(Get-Block $versions 'terraform')[0]
$encryption = @(Get-Block $terraform 'encryption')[0]
$backend = @(Get-Block $terraform 'backend "s3"')[0]
$kms = @(Get-Block $encryption 'key_provider "aws_kms" "audit"')[0]
$pbkdf2 = @(Get-Block $encryption 'key_provider "pbkdf2" "passphrase"')[0]

Test-Case 'the aws_kms key provider names the key by local.state_key_alias' (Test-Line $kms 'kms_key_id\s*=\s*"arn:aws:kms:\$\{var\.aws_region\}:\$\{var\.audit_account_id\}:\$\{local\.state_key_alias\}"')
Test-Case 'the pbkdf2 key provider reads var.state_passphrase' (Test-Line $pbkdf2 'passphrase\s*=\s*var\.state_passphrase')
Test-Case 'the aes_gcm audit method takes the aws_kms key provider' (Test-Line @(Get-Block $encryption 'method "aes_gcm" "audit"')[0] 'keys\s*=\s*key_provider\.aws_kms\.audit')
Test-Case 'the aes_gcm passphrase method takes the pbkdf2 key provider' (Test-Line @(Get-Block $encryption 'method "aes_gcm" "passphrase"')[0] 'keys\s*=\s*key_provider\.pbkdf2\.passphrase')
foreach ($name in 'state', 'plan') {
    $block = @(Get-Block $encryption $name)[0]
    Test-Case "the $name block's primary method is aes_gcm.audit" (Test-Line $block 'method\s*=\s*method\.aes_gcm\.audit')
    Test-Case "the $name block sets enforced = true" (Test-Line $block 'enforced\s*=\s*true')
    Test-Case "the $name block's fallback method is aes_gcm.passphrase" (Test-Line @(Get-Block $block 'fallback')[0] 'method\s*=\s*method\.aes_gcm\.passphrase')
}
Test-Case 'the backend names the bucket by local.state_bucket_prefix' (Test-Line $backend 'bucket\s*=\s*"\$\{local\.state_bucket_prefix\}-\$\{var\.audit_account_id\}"')
Test-Case 'the state key alias is local.state_key_alias' (Test-Line @(Get-Block $main 'resource "aws_kms_alias" "state"')[0] 'name\s*=\s*local\.state_key_alias')

$protected = @(
    '"aws_organizations_organization" "this"',
    '"aws_organizations_account" "audit"',
    '"aws_organizations_account" "identity"',
    '"aws_kms_key" "state"',
    '"aws_s3_bucket" "state"',
    '"aws_kms_key" "trail"',
    '"aws_s3_bucket" "trail"',
    '"aws_cloudtrail" "organization"',
    '"aws_identitystore_group" "administrators"',
    '"aws_ssoadmin_permission_set" "administrators"',
    '"aws_ssoadmin_managed_policy_attachment" "administrators"',
    '"aws_ssoadmin_account_assignment" "administrators_management"'
)
foreach ($resource in $protected) {
    $lifecycle = @(Get-Block @(Get-Block $main "resource $resource")[0] 'lifecycle')[0]
    Test-Case "resource $resource sets prevent_destroy = true" (Test-Line $lifecycle 'prevent_destroy\s*=\s*true')
}

$aws = @(Get-Block $providers 'provider "aws"')
Test-Case 'providers.tf has the three aws providers' ($aws.Count -eq 3)
foreach ($provider in $aws) {
    Test-Case 'each aws provider tags its resources with local.tags' (Test-Line @(Get-Block $provider 'default_tags')[0] 'tags\s*=\s*local\.tags')
}

if ($failures -gt 0) {
    Write-Host "$failures test(s) failed."
    exit 1
}
Write-Host 'All tests passed.'
