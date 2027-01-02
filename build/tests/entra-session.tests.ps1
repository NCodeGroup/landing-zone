#!/usr/bin/env pwsh
# Copyright © NCode Group
# SPDX-License-Identifier: Apache-2.0

#requires -version 7
# Tests build/Start-EntraSession.ps1 and build/Stop-EntraSession.ps1 against a stand-in for Microsoft Graph: functions
# named like the module's commands take their place, so nothing signs in or leaves this machine.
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
        Apps      = [System.Collections.Generic.List[string]]::new()
        Grants    = [System.Collections.Generic.List[string]]@('mine', 'organization', 'another')
        Roles     = [System.Collections.Generic.List[string]]::new()
        Connected = $false
        Expires   = $null
        FailOn    = ''
        Undead    = $false
        Missing   = ''
    }
    foreach ($name in $credentials) { Remove-Item "Env:$name" -ErrorAction Ignore }
}

function Connect-MgGraph { $script:tenant.Connected = $true }
function Disconnect-MgGraph { $script:tenant.Connected = $false }
function Get-MgContext { [pscustomobject]@{ TenantId = 'tenant' } }

function Invoke-MgGraphRequest([string]$Method, [string]$Uri, $Body) {
    if (-not $script:tenant.Connected) { throw 'not signed in' }
    $call = "$Method $($Uri -replace '^https://graph\.microsoft\.com/v1\.0/', '')"
    if ($script:tenant.FailOn -and $call -match $script:tenant.FailOn) { throw "refused: $call" }
    switch -Regex ($call) {
        '^POST applications$' {
            if ($Body.displayName -ne $sessionName) { throw 'wrong name' }
            $script:tenant.Apps.Add('app-1'); return @{ id = 'app-1'; appId = 'client-1' }
        }
        '^POST servicePrincipals$' { return @{ id = 'principal-1' } }
        '^GET servicePrincipals\?.*00000003-' {
            $roles = foreach ($r in 'Policy.Read.All', 'Policy.ReadWrite.AuthenticationMethod', 'Policy.ReadWrite.Authorization', 'RoleManagement.ReadWrite.Directory', 'User.ReadWrite.All', 'Mail.ReadWrite') {
                @{ id = $r; value = $r; allowedMemberTypes = @($r -eq $script:tenant.Missing ? 'User' : 'Application') }
            }
            return @{ value = @(@{ id = 'graph'; appRoles = $roles }) }
        }
        '^POST servicePrincipals/principal-1/appRoleAssignments$' { $script:tenant.Roles.Add($Body.appRoleId); return @{} }
        '^POST applications/app-1/addPassword$' {
            $script:tenant.Expires = [DateTime]::Parse($Body.passwordCredential.endDateTime).ToUniversalTime()
            return @{ secretText = 'stand-in' }
        }
        '^GET me\?' { return @{ id = 'me' } }
        '^GET applications\?' {
            if ($call -notmatch "displayName eq '$sessionName'") { throw 'wrong filter' }
            return @{ value = @($script:tenant.Apps | ForEach-Object { @{ id = $_ } }) }
        }
        '^DELETE applications/(.+)$' { if (-not $script:tenant.Undead) { $null = $script:tenant.Apps.Remove($Matches[1]) }; return }
        '^GET servicePrincipals\?.*14d82eec-' { return @{ value = @(@{ id = 'tools' }) } }
        '^GET servicePrincipals/tools/oauth2PermissionGrants$' { return @{ value = @($script:tenant.Grants | ForEach-Object { @{ id = $_; consentType = ($_ -eq 'organization' ? 'AllPrincipals' : 'Principal'); principalId = @{ mine = 'me'; another = 'someone' }[$_] } }) } }
        '^DELETE oauth2PermissionGrants/(.+)$' { $null = $script:tenant.Grants.Remove($Matches[1]); return }
        default { throw "unexpected call: $call" }
    }
}

function Test-Clean {
    -not $env:ARM_TENANT_ID -and -not $env:ARM_CLIENT_ID -and -not $env:ARM_CLIENT_SECRET -and -not $script:tenant.Connected
}

Reset-Tenant
. (Join-Path $build 'Start-EntraSession.ps1') 6> $null
Test-Case 'a session sets the credentials the providers read' ($env:ARM_TENANT_ID -eq 'tenant' -and $env:ARM_CLIENT_ID -eq 'client-1' -and $env:ARM_CLIENT_SECRET -eq 'stand-in')
Test-Case 'a session grants only the permissions live/entra needs' (($tenant.Roles | Sort-Object) -join ',' -eq 'Policy.Read.All,Policy.ReadWrite.AuthenticationMethod,Policy.ReadWrite.Authorization,RoleManagement.ReadWrite.Directory,User.ReadWrite.All')
Test-Case "a session's secret expires within two hours" ($tenant.Expires -gt [DateTime]::UtcNow.AddMinutes(110) -and $tenant.Expires -le [DateTime]::UtcNow.AddHours(2))
. (Join-Path $build 'Stop-EntraSession.ps1') 6> $null
Test-Case 'ending a session deletes its app' ($tenant.Apps.Count -eq 0)
Test-Case "ending a session withdraws its consent and keeps another person's" (($tenant.Grants -join ',') -eq 'another')
Test-Case 'ending a session clears the shell and signs out' (Test-Clean)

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
$tenant.Connected = $true
$tenant.Apps.AddRange([string[]]@('left-1', 'left-2'))
. (Join-Path $build 'Stop-EntraSession.ps1') 6> $null
Test-Case 'ending a session also deletes the apps earlier ones left' ($tenant.Apps.Count -eq 0)

Reset-Tenant
$tenant.Connected = $true
$tenant.Undead = $true
$tenant.Apps.Add('stuck')
$message = ''
try { . (Join-Path $build 'Stop-EntraSession.ps1') 6> $null } catch { $message = "$_" }
Test-Case 'an app that remains is reported' ($message -match '1 session app\(s\) remain')
Test-Case 'an app that remains keeps no consent' (($tenant.Grants -join ',') -eq 'another')
Test-Case 'an app that remains still signs the shell out' (Test-Clean)

foreach ($name in $credentials) { [Environment]::SetEnvironmentVariable($name, $callers[$name]) }

if ($failures -gt 0) {
    Write-Host "$failures test(s) failed."
    exit 1
}
Write-Host 'All tests passed.'
