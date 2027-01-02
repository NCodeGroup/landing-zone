#!/usr/bin/env pwsh
# Copyright © NCode Group
# SPDX-License-Identifier: Apache-2.0

#requires -version 7

<#
.SYNOPSIS
    Prints the whole plan that a pipeline's run made and its apply waits to use.
.DESCRIPTION
    Downloads the run's encrypted plan file and decrypts it with the audit account's key, so the owner reads the same file
    the apply uses (ADR-1016 decision 7). It changes nothing. It needs gh, aws and tofu, and an AWS sign-in as an
    administrator: aws sso login --profile ncode-mgmt-admin.
.PARAMETER RunId
    The run's ID, the number that ends its address. Without it, the newest run that waits for approval.
.PARAMETER Root
    The root under live/ whose pipeline made the plan, mail by default. Its workflow has the same name.
.PARAMETER AwsProfile
    The AWS profile of an administrator's sign-in in the management account, ncode-mgmt-admin by default.
.PARAMETER Region
    The Region of the audit account's key, us-west-2 by default.
#>
[CmdletBinding()]
param(
    [long]$RunId,
    [ValidateScript({ $_ -cmatch '^[a-z][a-z0-9-]*\z' })][string]$Root = 'mail',
    [string]$AwsProfile = 'ncode-mgmt-admin',
    [string]$Region = 'us-west-2'
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

$repository = 'NCodeGroup/landing-zone'
$folder = Join-Path (Split-Path -Parent $PSScriptRoot) 'live' $Root

function Invoke-Tool([string]$Command, [string[]]$Arguments) {
    $output = & $Command @Arguments
    if ($LASTEXITCODE) { throw "$Command $($Arguments[0]) failed with exit code $LASTEXITCODE." }
    $output
}

if (-not $RunId) {
    $waiting = @(Invoke-Tool gh @('run', 'list', '--repo', $repository, '--workflow', "$Root.yml", '--status', 'waiting', '--limit', '1', '--json', 'databaseId') | ConvertFrom-Json)
    if (-not $waiting) { throw "No run of $Root.yml waits for approval. Name one with -RunId." }
    $RunId = $waiting[0].databaseId
}
$run = Invoke-Tool gh @('run', 'view', "$RunId", '--repo', $repository, '--json', 'headBranch,headSha,workflowName,url') | ConvertFrom-Json
if ($run.headBranch -ne 'main' -or $run.workflowName -ne $Root) { throw "Run $RunId isn't a run of $Root.yml on main." }

$temp = Join-Path ([IO.Path]::GetTempPath()) "show-plan-$([guid]::NewGuid().ToString('n'))"
$names = 'AWS_PROFILE', 'AWS_REGION', 'AWS_ACCESS_KEY_ID', 'AWS_SECRET_ACCESS_KEY', 'AWS_SESSION_TOKEN', 'TF_VAR_audit_account_id', 'TF_VAR_aws_region'
$saved = @{}
foreach ($name in $names) { $saved[$name] = [Environment]::GetEnvironmentVariable($name) }
try {
    $null = Invoke-Tool gh @('run', 'download', "$RunId", '--repo', $repository, '--name', "tfplan-$Root", '--dir', $temp)

    foreach ($name in $names) { Remove-Item "Env:$name" -ErrorAction Ignore }
    $account = Invoke-Tool aws @('organizations', 'list-accounts', '--profile', $AwsProfile, '--region', $Region, '--query', "Accounts[?Name=='ncode-audit'].Id", '--output', 'text')
    if ($account -cnotmatch '^[0-9]{12}\z') { throw 'The organization lists no one account named ncode-audit.' }
    $session = Invoke-Tool aws @('sts', 'assume-role', '--profile', $AwsProfile, '--region', $Region, '--role-session-name', 'show-plan',
        '--role-arn', "arn:aws:iam::${account}:role/OrganizationAccountAccessRole", '--query', 'Credentials', '--output', 'json') | ConvertFrom-Json
    $env:AWS_ACCESS_KEY_ID = $session.AccessKeyId
    $env:AWS_SECRET_ACCESS_KEY = $session.SecretAccessKey
    $env:AWS_SESSION_TOKEN = $session.SessionToken
    $env:AWS_REGION = $Region
    $env:TF_VAR_audit_account_id = $account
    $env:TF_VAR_aws_region = $Region

    $null = Invoke-Tool tofu @("-chdir=$folder", 'init', '-backend=false', '-lockfile=readonly', '-input=false')
    "Run $RunId, commit $($run.headSha.Substring(0, 7)): $($run.url)"
    Invoke-Tool tofu @("-chdir=$folder", 'show', '-no-color', (Join-Path $temp "$Root.tfplan"))
}
finally {
    foreach ($name in $names) {
        if ($null -eq $saved[$name]) { Remove-Item "Env:$name" -ErrorAction Ignore }
        else { Set-Item "Env:$name" $saved[$name] }
    }
    Remove-Item -Recurse -Force -LiteralPath $temp -ErrorAction Ignore
}
