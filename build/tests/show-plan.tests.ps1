#!/usr/bin/env pwsh
# Copyright © NCode Group
# SPDX-License-Identifier: Apache-2.0

#requires -version 7
# Tests build/Show-Plan.ps1 offline: functions named gh, aws and tofu stand in for the tools, which PowerShell calls before
# any program of the same name. It fails when the script shows a plan of another branch or workflow, carries on after a
# tool failed or after the organization named no one audit account, decrypts with other credentials than the audit
# account's, or leaves those credentials or the downloaded file behind.
[CmdletBinding()]
param()

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

$script = Join-Path (Split-Path -Parent $PSScriptRoot) 'Show-Plan.ps1'
$failures = 0

function Test-Case([string]$Name, [bool]$Ok) {
    if ($Ok) { Write-Host "PASS  $Name" }
    else {
        Write-Host "FAIL  $Name"
        $script:failures++
    }
}

function global:Invoke-Fake([string]$Tool, [string[]]$Arguments) {
    $line = "$Tool $($Arguments -join ' ')"
    $fake.Calls.Add($line)
    $global:LASTEXITCODE = 0
    if ($fake.Fail -and $line -match $fake.Fail) { $global:LASTEXITCODE = 1; return }
    switch -Regex ($line) {
        '^gh run list' { $fake.Waiting }
        '^gh run view' { $fake.Run }
        '^gh run download' {
            $fake.Temp = $Arguments[[array]::IndexOf($Arguments, '--dir') + 1]
            $null = New-Item -ItemType Directory -Path $fake.Temp
            Set-Content -LiteralPath (Join-Path $fake.Temp 'mail.tfplan') -Value 'encrypted'
        }
        '^aws organizations' { $fake.Account }
        '^aws sts' { '{"AccessKeyId":"audit-key","SecretAccessKey":"audit-secret","SessionToken":"audit-session"}' }
        '^tofu .* show' {
            $fake.Shown = "$env:AWS_ACCESS_KEY_ID $env:AWS_SECRET_ACCESS_KEY $env:AWS_SESSION_TOKEN [$env:AWS_PROFILE] $env:TF_VAR_audit_account_id $(Test-Path -LiteralPath $Arguments[-1])"
            'the whole plan'
        }
    }
}
function global:gh { Invoke-Fake gh $args }
function global:aws { Invoke-Fake aws $args }
function global:tofu { Invoke-Fake tofu $args }

# Runs the script against the fakes, with Change over their defaults.
function Invoke-Case([hashtable]$Change = @{}, [hashtable]$Parameters = @{}) {
    $global:fake = @{
        Calls   = [Collections.Generic.List[string]]::new()
        Fail    = ''
        Waiting = '[{"databaseId":42}]'
        Run     = '{"headBranch":"main","headSha":"0123456789abcdef","workflowName":"mail","url":"https://example.invalid/42"}'
        Account = '222222222222'
        Temp    = ''
        Shown   = ''
    }
    foreach ($key in $Change.Keys) { $fake[$key] = $Change[$key] }
    $result = @{ Output = ''; Failure = '' }
    try { $result.Output = (& $script @Parameters) -join "`n" }
    catch { $result.Failure = $_.Exception.Message }
    $result
}

$names = 'AWS_PROFILE', 'AWS_REGION', 'AWS_ACCESS_KEY_ID', 'AWS_SECRET_ACCESS_KEY', 'AWS_SESSION_TOKEN', 'TF_VAR_audit_account_id', 'TF_VAR_aws_region'
$before = @{}
foreach ($name in $names) { $before[$name] = [Environment]::GetEnvironmentVariable($name) }
try {
    foreach ($name in $names) { Remove-Item "Env:$name" -ErrorAction Ignore }
    $env:AWS_PROFILE = 'the-callers'
    function Test-Clean { $env:AWS_PROFILE -ceq 'the-callers' -and -not $env:AWS_ACCESS_KEY_ID -and -not $env:AWS_SESSION_TOKEN -and -not $env:TF_VAR_audit_account_id -and -not ($fake.Temp -and (Test-Path -LiteralPath $fake.Temp)) }

    $case = Invoke-Case
    Test-Case 'it shows the newest run that waits' ($case.Output -match 'the whole plan' -and $case.Output -match 'Run 42, commit 0123456:' -and $fake.Calls[0] -match '--status waiting')
    Test-Case "it decrypts the downloaded file with the audit account's credentials alone" ($fake.Shown -ceq 'audit-key audit-secret audit-session [] 222222222222 True')
    Test-Case 'it only reads' (-not ($fake.Calls -match '^tofu .* (apply|plan|destroy|import|state)( |$)') -and -not ($fake.Calls -match 'approve|deployments'))
    Test-Case "it puts the caller's environment back and deletes the file" (Test-Clean)

    $case = Invoke-Case -Parameters @{ RunId = 7 }
    Test-Case '-RunId names another run' ($case.Output -match 'Run 7,' -and -not ($fake.Calls -match '^gh run list'))

    $case = Invoke-Case @{ Waiting = '[]' }
    Test-Case 'it stops when no run waits' ($case.Failure -match 'waits for approval' -and $fake.Calls.Count -eq 1)

    foreach ($other in @{ headBranch = 'topic' }, @{ workflowName = 'validate' }) {
        $run = @{ headBranch = 'main'; headSha = '0123456789abcdef'; workflowName = 'mail'; url = 'https://example.invalid/42' }
        foreach ($key in $other.Keys) { $run[$key] = $other[$key] }
        $case = Invoke-Case @{ Run = (ConvertTo-Json $run -Compress) }
        Test-Case "it refuses a run whose $($other.Keys) is $($other.Values)" ($case.Failure -match "isn't a run of mail.yml on main" -and -not ($fake.Calls -match 'download'))
    }

    foreach ($account in '', '12345', "222222222222`t333333333333", "222222222222`n", '٢٢٢٢٢٢٢٢٢٢٢٢') {
        $case = Invoke-Case @{ Account = $account }
        Test-Case "it refuses the account ID '$($account -replace '\s', '~')'" ($case.Failure -match 'no one account named' -and -not ($fake.Calls -match '^aws sts') -and (Test-Clean))
    }

    foreach ($step in 'gh run list', 'gh run view', 'gh run download', 'aws organizations', 'aws sts', 'tofu .* init', 'tofu .* show') {
        $case = Invoke-Case @{ Fail = "^$step" }
        Test-Case "it stops when '$step' fails" ($case.Failure -match 'failed with exit code 1' -and $fake.Calls[-1] -match "^$step" -and -not $case.Output -and (Test-Clean))
    }

    foreach ($root in '../entra', 'Mail', "mail`n") {
        $case = Invoke-Case -Parameters @{ Root = $root }
        Test-Case "it refuses the root '$($root.Trim())'$(if ($root -match '\n') { ' with a line break' })" ($case.Failure -and $fake.Calls.Count -eq 0)
    }
}
finally {
    foreach ($name in $names) {
        if ($null -eq $before[$name]) { Remove-Item "Env:$name" -ErrorAction Ignore }
        else { Set-Item "Env:$name" $before[$name] }
    }
    Remove-Item Function:\gh, Function:\aws, Function:\tofu, Function:\Invoke-Fake
    Remove-Variable fake -Scope Global -ErrorAction Ignore
}

if ($failures -gt 0) {
    Write-Host "$failures test(s) failed."
    exit 1
}
Write-Host 'All tests passed.'
# The last fake failure left its exit code behind.
exit 0
