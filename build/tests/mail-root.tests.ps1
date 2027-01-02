#!/usr/bin/env pwsh
# Copyright © NCode Group
# SPDX-License-Identifier: Apache-2.0

#requires -version 7
# Tests the settings of live/mail that its `tofu test` cases can't reach: a mocked plan reads no `terraform` block, so it
# holds neither the encryption block nor the backend. This script reads live/mail's versions.tf and main.tf and
# live/bootstrap's main.tf, without their comment lines, and fails when the state or the plan block lacks the aws_kms
# method or `enforced = true`; when the backend or the key provider names another bucket or key alias than live/bootstrap
# creates; or when the backend's key isn't mail's own. It also reads .github/workflows/mail.yml, and fails when a pull
# request can start the pipeline, when the apply could start without the owner's approval or make a plan of its own, when
# the plan's values reach the public log, when a job other than the apply signs in to Microsoft, or when the plan file is
# kept longer than a day. Last, it runs live/mail/set-branding.sh with a curl of its own that sends nothing. It needs
# bash, jq and sed.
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

$versions = Get-Tf 'mail' 'versions.tf'
$main = Get-Tf 'mail' 'main.tf'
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
Test-Case 'the backend keeps the state under mail/terraform.tfstate' (Test-Line $backend 'key[ \t]*=[ \t]*"mail/terraform\.tfstate"')
foreach ($name in 'state_bucket_prefix', 'state_key_alias') {
    $value = [regex]::Match($bootstrapLocals, "(?m)^[ \t]*${name}[ \t]*=[ \t]*(""[^""]*"")").Groups[1].Value
    Test-Case "local.$name matches live/bootstrap's" ($value -and (Test-Line $locals "${name}[ \t]*=[ \t]*$([regex]::Escape($value))"))
}

$workflowText = Get-Content -Raw -LiteralPath (Join-Path (Split-Path -Parent $live) '.github/workflows/mail.yml')

# The name of each rule the workflow's text breaks.
function Get-WorkflowFault([string]$Text) {
    $workflow = $Text -replace '(?m)^[ \t]*#.*$', ''
    $planJob, $applyJob = $workflow -split '(?m)^  apply:[ \t]*$', 2
    $rules = [ordered]@{
        'no pull request starts the pipeline'                       = $workflow -notmatch 'pull_request|workflow_run'
        'the plan job runs in mail-plan, for main alone'            = $planJob -match '(?m)^    environment: mail-plan$' -and $planJob -match "(?m)^    if: github\.ref == 'refs/heads/main'$"
        'the apply job waits in mail, and no scheduled run reaches it' = $applyJob -match '(?m)^    environment: mail$' -and $applyJob -match "(?m)^    if: github\.event_name != 'schedule' && "
        'the apply job applies the downloaded plan and makes none'  = $applyJob -match 'tofu apply [^|\n]* mail\.tfplan ' -and $applyJob -match 'name: tfplan-mail' -and $applyJob -notmatch 'tofu plan|auto-approve'
        "the plan job sends OpenTofu's own output nowhere"          = $planJob -match 'tofu plan [^\n]* > /dev/null '
        'the apply job alone signs in to Microsoft'                 = $applyJob -match 'entra-client-id:' -and $planJob -notmatch 'entra-client-id:'
        'the artifact is kept for one day'                          = $planJob -match '(?m)^          retention-days: 1$'
    }
    $rules.Keys.Where({ -not $rules[$_] })
}

$faults = @(Get-WorkflowFault $workflowText)
Test-Case "mail.yml breaks no rule of its pipeline$(if ($faults) { ": $($faults -join '; ')" })" ($faults.Count -eq 0)
foreach ($change in @(
        @('no pull request starts the pipeline', '  workflow_dispatch:', '  pull_request:'),
        @('the plan job runs in mail-plan, for main alone', '    environment: mail-plan', ''),
        @('the plan job runs in mail-plan, for main alone', "    if: github.ref == 'refs/heads/main'", ''),
        @('the apply job waits in mail, and no scheduled run reaches it', "    environment: mail`n", "`n"),
        @('the apply job waits in mail, and no scheduled run reaches it', "github.event_name != 'schedule' && needs", 'needs'),
        @('the apply job applies the downloaded plan and makes none', 'tofu apply -no-color', "tofu plan -out=mail.tfplan`n          tofu apply -no-color"),
        @('the apply job applies the downloaded plan and makes none', ' mail.tfplan | sed', ' -auto-approve | sed'),
        @("the plan job sends OpenTofu's own output nowhere", ' > /dev/null', ''),
        @('the apply job alone signs in to Microsoft', 'job: mail-plan', "job: mail-plan`n          entra-client-id: x"),
        @('the artifact is kept for one day', 'retention-days: 1', 'retention-days: 5'))) {
    $rule, $from, $to = $change
    $broken = $workflowText.Replace($from, $to)
    Test-Case "a workflow with '$($to.Trim())' for '$($from.Trim())' breaks: $rule" ($broken -cne $workflowText -and @(Get-WorkflowFault $broken) -ccontains $rule)
}

# What the public log shows, from the workflow's own jq program and sed filter.
$program = [regex]::Match($workflowText, "(?s)tofu show -json mail\.tfplan \| jq -r '(.*?)'\)").Groups[1].Value
$plan = ConvertTo-Json -Depth 8 -Compress @{
    resource_changes = @(
        @{ address = 'a.new'; change = @{ actions = @('create'); after = @{ content = 'hidden-value' } } }
        @{ address = 'a.changed'; change = @{ actions = @('update'); before = @{ content = 'hidden-value' } } }
        @{ address = 'a.gone'; change = @{ actions = @('delete'); before = @{ content = 'hidden-value' } } }
        @{ address = 'a.replaced'; change = @{ actions = @('delete', 'create'); after = @{ content = 'hidden-value' } } }
        @{ address = 'a.same'; change = @{ actions = @('no-op'); after = @{ content = 'hidden-value' } } }
        @{ address = 'data.a.read'; change = @{ actions = @('read'); after = @{ content = 'hidden-value' } } }
    )
    output_changes   = @{ records = @{ actions = @('update'); after = 'hidden-value' } }
}
$summary = if ($program) { @($plan | jq -r $program) -join '; ' }
Test-Case "the plan's summary shows each change's action and address, and no value" ($summary -ceq 'create a.new; update a.changed; DELETE a.gone; REPLACE a.replaced; update output.records')

$filter = [regex]::Match($workflowText, "\| sed -e '([^']*)' -e '([^']*)'")
$log = "a.new: Creation complete after 1s [id=hidden-value]`n`nApply complete! Resources: 1 added.`n`nOutputs:`n`nrecords = [`n  `"hidden-value`",`n]"
$shown = if ($filter.Success) { @($log | sed -e $filter.Groups[1].Value -e $filter.Groups[2].Value) -join "`n" }
Test-Case "the apply's log shows its progress, and no resource ID or output" ($shown -cmatch 'a\.new: Creation complete' -and $shown -cmatch 'Apply complete!' -and $shown -cnotmatch 'hidden-value|records')

$regions = @([regex]::Match($workflowText, '(?m)^  REGION: (\S+)$').Groups[1].Value
    [regex]::Match((Get-Content -Raw -LiteralPath (Join-Path (Split-Path -Parent $PSScriptRoot) 'Show-Plan.ps1')), "\`$Region = '([^']+)'").Groups[1].Value)
Test-Case "build/Show-Plan.ps1's Region is the workflow's" ($regions[0] -and $regions[0] -ceq $regions[1])

# What set-branding.sh asks of Microsoft Graph, from a curl that sends nothing: it logs each request on a line of its own,
# and answers one with --fail-with-body by FAKE_EXIT, and any other with the status FAKE_FOUND for a GET or else FAKE_LEFT.
$work = Join-Path ([IO.Path]::GetTempPath()) "mail-root-$([guid]::NewGuid().ToString('N'))"
$saved = $env:PATH, $env:GRAPH_TOKEN, $env:GRAPH_ORGANIZATION
$standIn = @'
#!/usr/bin/env bash
method=GET fail='' out=/dev/null
printf '%s|' "$@" >> "$FAKE_LOG"
sed 's/^/stdin:/' >> "$FAKE_LOG"
while (($#)); do
  case $1 in
    --request) method=$2; shift ;;
    --fail-with-body) fail=yes ;;
    --output) out=$2; shift ;;
  esac
  shift
done
if [[ -z $fail ]]; then
  if [[ $method == GET ]]; then printf %s "$FAKE_FOUND"; else printf %s "$FAKE_LEFT"; fi
elif [[ $FAKE_EXIT != 0 ]]; then
  printf '{"error":{"code":"Refused","message":"hidden-value"}}' > "$out"
  exit "$FAKE_EXIT"
fi
'@

# Runs set-branding.sh, and returns its exit code, its output and the requests it made.
function Invoke-Branding([string]$Property, [string]$Value, [string]$Found = '200', [string]$Left = '404', [string]$Exit = '0') {
    $env:FAKE_LOG = Join-Path $work 'log'
    $env:FAKE_FOUND, $env:FAKE_LEFT, $env:FAKE_EXIT = $Found, $Left, $Exit
    Set-Content -LiteralPath $env:FAKE_LOG -Value $null -NoNewline
    $output = bash (Join-Path $live 'mail/set-branding.sh') $Property $Value 2>&1
    [pscustomobject]@{ Exit = $LASTEXITCODE; Output = "$output"; Requests = @(Get-Content -LiteralPath $env:FAKE_LOG) }
}

# True when the requests are the expected ones, in order, each given as what its line must contain.
function Test-Request([string[]]$Requests, [string[][]]$Expected) {
    if ($Requests.Count -ne $Expected.Count) { return $false }
    for ($i = 0; $i -lt $Expected.Count; $i++) {
        foreach ($part in $Expected[$i]) { if (-not $Requests[$i].Contains($part)) { return $false } }
    }
    $true
}

try {
    $null = New-Item -ItemType Directory -Path $work
    $curl = Join-Path $work 'curl'
    Set-Content -LiteralPath $curl -Value $standIn
    chmod +x $curl
    $env:PATH = "$work$([IO.Path]::PathSeparator)$env:PATH"
    if ((bash -c 'command -v curl') -cne $curl) { throw 'The stand-in curl is not the one bash finds, so the script would call Microsoft.' }
    $env:GRAPH_TOKEN = 'hidden-token'
    $env:GRAPH_ORGANIZATION = 'tenant'
    $url = '|https://graph.microsoft.com/v1.0/organization/tenant/branding'
    $read = @('Accept-Language: 0', "$url|")
    $make = @('--request|POST', '{"id":"en-US","backgroundColor":"#F7F7F4"}', "$url/localizations|")
    $delete = @('--request|DELETE', "$url/localizations/en-US|")
    $set = @('--request|PATCH', 'Accept-Language: 0', '{"backgroundColor":"#F7F7F4"}', "$url|")

    $run = Invoke-Branding backgroundColor '#F7F7F4' -Found 404
    Test-Case 'set-branding.sh makes the branding of a tenant that has none, and leaves no localized one' ($run.Exit -eq 0 -and (Test-Request $run.Requests @($read, $make, $delete, $set)))
    foreach ($left in '404', '204') {
        $run = Invoke-Branding backgroundColor '#F7F7F4' -Left $left
        Test-Case "set-branding.sh sets the color of a branding that exists, when the localized one gives $left" ($run.Exit -eq 0 -and (Test-Request $run.Requests @($read, $delete, $set)))
    }
    Test-Case 'set-branding.sh changes nothing when it may not read the branding' ((Invoke-Branding backgroundColor '#F7F7F4' -Found 403).Exit -eq 1 -and @(Get-Content -LiteralPath $env:FAKE_LOG).Count -eq 1)
    Test-Case "set-branding.sh fails when it can't delete the localized branding" ((Invoke-Branding backgroundColor '#F7F7F4' -Left 403).Exit -eq 1)
    foreach ($property in 'bannerLogo', 'squareLogo', 'favicon') {
        $run = Invoke-Branding $property 'a b.png'
        Test-Case "set-branding.sh uploads $property as a PNG" ($run.Exit -eq 0 -and (Test-Request $run.Requests (, @('--request|PUT', 'Content-Type: image/png', '|@a b.png|', "$url/localizations/0/$property|"))))
    }
    Test-Case 'set-branding.sh gives curl the token on its standard input alone' ($run.Requests[0] -cmatch '^(?!.*hidden-token.*stdin:).*\|stdin:header = "Authorization: Bearer hidden-token"$')

    $run = Invoke-Branding favicon 'a.png' -Exit 22
    Test-Case "set-branding.sh fails when Microsoft refuses the request, and shows the error's code alone" ($run.Exit -eq 1 -and $run.Output -cmatch 'Refused' -and $run.Output -cnotmatch 'hidden')
    Test-Case 'set-branding.sh refuses a property it has no request for' ((Invoke-Branding customCSS 'a.css').Exit -eq 2)
    $env:GRAPH_TOKEN = $null
    Test-Case 'set-branding.sh fails without a token' ((Invoke-Branding favicon 'a.png').Exit -ne 0)
}
finally {
    $env:PATH, $env:GRAPH_TOKEN, $env:GRAPH_ORGANIZATION = $saved
    $env:FAKE_LOG = $env:FAKE_FOUND = $env:FAKE_LEFT = $env:FAKE_EXIT = $null
    Remove-Item -Recurse -Force -LiteralPath $work -ErrorAction SilentlyContinue
}

if ($failures -gt 0) {
    Write-Host "$failures test(s) failed."
    exit 1
}
Write-Host 'All tests passed.'
# Without this, a caller in the same PowerShell reads the exit code of the last command a case expects to fail.
exit 0
