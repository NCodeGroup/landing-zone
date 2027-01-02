#!/usr/bin/env pwsh
# Copyright © NCode Group
# SPDX-License-Identifier: Apache-2.0

#requires -version 7
# Tests build/Start-EntraSession.ps1 and build/Stop-EntraSession.ps1 against a stand-in for Microsoft's sign-in and
# Microsoft Graph: a function named Invoke-RestMethod takes the command's place, so nothing signs in or leaves this
# machine.
[CmdletBinding()]
param()

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

$build = Split-Path -Parent $PSScriptRoot
$sessionName = 'NCode Group Bootstrap Session'
$failures = 0
$credentials = 'ARM_TENANT_ID', 'ARM_CLIENT_ID', 'ARM_CLIENT_SECRET'
$callers = @{}
foreach ($name in $credentials) { $callers[$name] = [Environment]::GetEnvironmentVariable($name) }

function Test-Case([string]$Name, [bool]$Ok) {
    if ($Ok) { Write-Host "PASS  $Name" }
    else {
        Write-Host "FAIL  $Name"
        $script:failures++
    }
}

function Reset-Tenant {
    $script:tenant = @{
        Apps    = [System.Collections.Generic.List[string]]::new()
        Grants  = [System.Collections.Generic.List[string]]@('mine', 'organization', 'another')
        Roles   = [System.Collections.Generic.List[string]]::new()
        Waits   = [System.Collections.Generic.List[int]]::new()
        Answers = [System.Collections.Generic.Queue[string]]@('authorization_pending', 'slow_down')
        Token   = ''
        Expires = $null
        FailOn  = ''
        Undead  = $false
        Missing = ''
        Lasts   = 900
    }
    foreach ($name in $credentials) { Remove-Item "Env:$name" -ErrorAction Ignore }
    Remove-Variable entraToken -Scope Script -ErrorAction Ignore
}

function Start-Sleep([int]$Seconds) { $script:tenant.Waits.Add($Seconds) }

function New-Token([string]$Name) {
    $script:tenant.Token = $Name
    [pscustomobject]@{ access_token = $Name; refresh_token = 'renew' }
}

function Invoke-RestMethod([string]$Method, [string]$Uri, $Body, [hashtable]$Headers, [string]$ContentType, [int]$TimeoutSec, [switch]$SkipHttpErrorCheck) {
    if ($TimeoutSec -le 0) { throw "no timeout: $Uri" }
    $call = "$Method $($Uri -replace '^https://(graph\.microsoft\.com/v1\.0|login\.microsoftonline\.com/ncodegroup\.onmicrosoft\.com)/', '')"
    if ($script:tenant.FailOn -and $call -match $script:tenant.FailOn) { throw "refused: $call" }
    if ($Uri -like 'https://graph.microsoft.com/*') {
        if ($Headers.Authorization -ne "Bearer $($script:tenant.Token)") { throw 'not signed in' }
        if ($Body) {
            if ($ContentType -ne 'application/json') { throw 'the body is not sent as JSON' }
            $Body = ConvertFrom-Json $Body -DateKind String
        }
    }
    switch -Regex ($call) {
        '^POST oauth2/v2\.0/devicecode$' { return [pscustomobject]@{ verification_uri = 'https://example.test'; user_code = 'CODE'; device_code = 'device'; expires_in = $script:tenant.Lasts; interval = 5 } }
        '^POST oauth2/v2\.0/token$' {
            if ($Body.grant_type -eq 'refresh_token') {
                if ($Body.refresh_token -ne 'renew') { throw 'wrong refresh token' }
                return New-Token 'renewed'
            }
            if ($Body.device_code -ne 'device' -or -not $SkipHttpErrorCheck) { throw 'wrong token request' }
            if ($script:tenant.Answers.Count -gt 0) {
                $answer = $script:tenant.Answers.Dequeue()
                if ($answer -eq 'no network') { throw $answer }
                return [pscustomobject]@{ error = $answer }
            }
            return New-Token 'first'
        }
        '^GET v2\.0/\.well-known/openid-configuration$' { return [pscustomobject]@{ issuer = 'https://login.microsoftonline.com/tenant/v2.0' } }
        '^POST applications$' {
            if ($Body.displayName -ne $sessionName) { throw 'wrong name' }
            $script:tenant.Apps.Add('app-1'); return [pscustomobject]@{ id = 'app-1'; appId = 'client-1' }
        }
        '^POST servicePrincipals$' { return [pscustomobject]@{ id = 'principal-1' } }
        '^GET servicePrincipals\?.*00000003-' {
            $roles = foreach ($r in 'Application.ReadWrite.All', 'AppRoleAssignment.ReadWrite.All', 'Domain.ReadWrite.All', 'Policy.Read.All', 'Policy.ReadWrite.AuthenticationMethod', 'Policy.ReadWrite.Authorization', 'RoleManagement.ReadWrite.Directory', 'User.ReadWrite.All', 'Mail.ReadWrite') {
                [pscustomobject]@{ id = $r; value = $r; allowedMemberTypes = @($r -eq $script:tenant.Missing ? 'User' : 'Application') }
            }
            return [pscustomobject]@{ value = @([pscustomobject]@{ id = 'graph'; appRoles = $roles }) }
        }
        '^POST servicePrincipals/principal-1/appRoleAssignments$' { $script:tenant.Roles.Add($Body.appRoleId); return }
        '^POST applications/app-1/addPassword$' {
            $script:tenant.Expires = [DateTime]::Parse($Body.passwordCredential.endDateTime).ToUniversalTime()
            return [pscustomobject]@{ secretText = 'stand-in' }
        }
        '^GET me\?' { return [pscustomobject]@{ id = 'me' } }
        '^GET applications\?' {
            if ($call -notmatch "displayName eq '$sessionName'") { throw 'wrong filter' }
            return [pscustomobject]@{ value = @($script:tenant.Apps | ForEach-Object { [pscustomobject]@{ id = $_ } }) }
        }
        '^DELETE applications/(.+)$' { if (-not $script:tenant.Undead) { $null = $script:tenant.Apps.Remove($Matches[1]) }; return }
        '^GET servicePrincipals\?.*14d82eec-' { return [pscustomobject]@{ value = @([pscustomobject]@{ id = 'tools' }) } }
        '^GET servicePrincipals/tools/oauth2PermissionGrants$' {
            return [pscustomobject]@{
                value = @($script:tenant.Grants | ForEach-Object {
                        [pscustomobject]@{ id = $_; consentType = ($_ -eq 'organization' ? 'AllPrincipals' : 'Principal'); principalId = @{ mine = 'me'; another = 'someone' }[$_] }
                    })
            }
        }
        '^DELETE oauth2PermissionGrants/(.+)$' { $null = $script:tenant.Grants.Remove($Matches[1]); return }
        default { throw "unexpected call: $call" }
    }
}

function Test-Clean {
    -not $env:ARM_TENANT_ID -and -not $env:ARM_CLIENT_ID -and -not $env:ARM_CLIENT_SECRET -and -not (Get-Variable entraToken -Scope Script -ErrorAction Ignore)
}

foreach ($script in @('Start-EntraSession.ps1', 'Signs in to '), @('Stop-EntraSession.ps1', 'Ends the session ')) {
    Test-Case "Get-Help shows $($script[0])'s own help" ((Get-Help (Join-Path $build $script[0])).Synopsis.TrimStart().StartsWith($script[1], [StringComparison]::Ordinal))
}

Reset-Tenant
. (Join-Path $build 'Start-EntraSession.ps1') 6> $null
Test-Case 'a sign-in waits for the owner, and longer when Microsoft asks for it' (($tenant.Waits -join ',') -eq '5,5,10')
Test-Case 'a session sets the credentials the providers read' ($env:ARM_TENANT_ID -eq 'tenant' -and $env:ARM_CLIENT_ID -eq 'client-1' -and $env:ARM_CLIENT_SECRET -eq 'stand-in')
Test-Case 'a session grants only the permissions live/entra needs' (($tenant.Roles | Sort-Object) -join ',' -eq 'Application.ReadWrite.All,AppRoleAssignment.ReadWrite.All,Domain.ReadWrite.All,Policy.Read.All,Policy.ReadWrite.AuthenticationMethod,Policy.ReadWrite.Authorization,RoleManagement.ReadWrite.Directory,User.ReadWrite.All')
Test-Case "a session's secret expires within two hours" ($tenant.Expires -gt [DateTime]::UtcNow.AddMinutes(110) -and $tenant.Expires -le [DateTime]::UtcNow.AddHours(2))
. (Join-Path $build 'Stop-EntraSession.ps1') 6> $null
Test-Case 'ending a session renews the sign-in first' ($tenant.Token -eq 'renewed')
Test-Case 'ending a session deletes its app' ($tenant.Apps.Count -eq 0)
Test-Case "ending a session withdraws its consent and keeps another person's" (($tenant.Grants -join ',') -eq 'another')
Test-Case 'ending a session leaves no credential in the shell' (Test-Clean)

Reset-Tenant
$tenant.Answers = [System.Collections.Generic.Queue[string]]@('authorization_pending', 'authorization_declined')
$message = ''
try { . (Join-Path $build 'Start-EntraSession.ps1') 6> $null } catch { $message = "$_" }
Test-Case 'a refused sign-in says why and makes no app' ($message -eq 'Microsoft refused the sign-in: authorization_declined' -and $tenant.Apps.Count -eq 0 -and (Test-Clean))

Reset-Tenant
$tenant.Lasts = 0
$message = ''
try { . (Join-Path $build 'Start-EntraSession.ps1') 6> $null } catch { $message = "$_" }
Test-Case 'a code that expires says so and makes no app' ($message -match '^The code expired' -and $tenant.Apps.Count -eq 0 -and (Test-Clean))

Reset-Tenant
$tenant.Answers = [System.Collections.Generic.Queue[string]]@('no network', 'authorization_pending')
. (Join-Path $build 'Start-EntraSession.ps1') 6> $null
Test-Case 'a sign-in outlasts a failed request' ($env:ARM_CLIENT_ID -eq 'client-1' -and $tenant.Waits.Count -eq 3)

Reset-Tenant
$tenant.FailOn = 'appRoleAssignments'
$message = ''
try { . (Join-Path $build 'Start-EntraSession.ps1') 6> $null } catch { $message = "$_" }
Test-Case 'a session that fails half way says why' ($message -match '^refused: POST servicePrincipals/principal-1/appRoleAssignments')
Test-Case 'a session that fails half way leaves nothing behind' ($tenant.Apps.Count -eq 0 -and ($tenant.Grants -join ',') -eq 'another' -and (Test-Clean))

Reset-Tenant
$tenant.FailOn = 'appRoleAssignments|^DELETE applications'
$message = ''
try { . (Join-Path $build 'Start-EntraSession.ps1') 6> $null 3> $null } catch { $message = "$_" }
Test-Case 'a session whose cleanup fails too still says why it failed' ($message -match '^refused: POST servicePrincipals/principal-1/appRoleAssignments')

Reset-Tenant
$tenant.Missing = 'User.ReadWrite.All'
$message = ''
try { . (Join-Path $build 'Start-EntraSession.ps1') 6> $null } catch { $message = "$_" }
Test-Case 'a permission Microsoft Graph lacks stops the session' ($message -match 'no application permission named User\.ReadWrite\.All' -and $tenant.Apps.Count -eq 0 -and (Test-Clean))

Reset-Tenant
$tenant.Apps.AddRange([string[]]@('left-1', 'left-2'))
. (Join-Path $build 'Start-EntraSession.ps1') 6> $null
$tenant.FailOn = 'oauth2/v2\.0/token'
. (Join-Path $build 'Stop-EntraSession.ps1') 6> $null 3> $null
Test-Case 'ending a session also deletes the apps earlier ones left, even when the sign-in is not renewed' ($tenant.Apps.Count -eq 0)

Reset-Tenant
. (Join-Path $build 'Start-EntraSession.ps1') 6> $null
$tenant.Undead = $true
$message = ''
try { . (Join-Path $build 'Stop-EntraSession.ps1') 6> $null } catch { $message = "$_" }
Test-Case 'an app that remains is reported' ($message -match '1 session app\(s\) remain')
Test-Case 'an app that remains keeps no consent' (($tenant.Grants -join ',') -eq 'another')
Test-Case 'an app that remains leaves no credential in the shell' (Test-Clean)

Reset-Tenant
$message = ''
try { . (Join-Path $build 'Stop-EntraSession.ps1') 6> $null } catch { $message = "$_" }
Test-Case 'ending a session in another shell says to sign in first' ($message -match '^This shell holds no session')

foreach ($name in $credentials) { [Environment]::SetEnvironmentVariable($name, $callers[$name]) }

if ($failures -gt 0) {
    Write-Host "$failures test(s) failed."
    exit 1
}
Write-Host 'All tests passed.'
