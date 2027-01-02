#!/usr/bin/env pwsh
# Copyright © NCode Group
# SPDX-License-Identifier: Apache-2.0

#requires -version 7

<#
.SYNOPSIS
    Signs in to NCode Group's Microsoft tenant and makes the app that one apply of live/entra uses.
.DESCRIPTION
    Dot-source it, so the credentials it sets stay in this shell alone. The owner approves the sign-in in a browser. The
    app's secret expires after two hours; build/Stop-EntraSession.ps1 deletes the app, and is run after every session.
#>
[CmdletBinding()]
param([string]$TenantId = 'ncodegroup.onmicrosoft.com')

$ErrorActionPreference = 'Stop'

# What live/entra's resources need, as Microsoft Graph application permissions.
$entraRoles = @(
    'Application.ReadWrite.All'
    'AppRoleAssignment.ReadWrite.All'
    'Domain.ReadWrite.All'
    'Policy.Read.All'
    'Policy.ReadWrite.AuthenticationMethod'
    'Policy.ReadWrite.Authorization'
    'RoleManagement.ReadWrite.Directory'
    'User.ReadWrite.All'
)
$entraScopes = @('Application.ReadWrite.All', 'AppRoleAssignment.ReadWrite.All', 'DelegatedPermissionGrant.ReadWrite.All', 'User.Read')

# Microsoft Graph Command Line Tools, Microsoft's own app, signs the owner in. Stop-EntraSession.ps1 takes $entraTools,
# $entraLogin, $entraTimeout, $entraToken and Invoke-EntraGraph from this shell.
$entraTools = '14d82eec-204b-4c2f-b7e8-296a70dab67e'
$entraLogin = "https://login.microsoftonline.com/$TenantId/oauth2/v2.0"
$entraTimeout = 60

function Invoke-EntraGraph([string]$Method, [string]$Path, $Body) {
    $request = @{
        Method     = $Method
        Uri        = "https://graph.microsoft.com/v1.0/$Path"
        Headers    = @{ Authorization = "Bearer $($entraToken.access_token)" }
        TimeoutSec = $entraTimeout
    }
    if ($Body) {
        $request.Body = ConvertTo-Json -InputObject $Body -Depth 5
        $request.ContentType = 'application/json'
    }
    Invoke-RestMethod @request
}

$entraDevice = Invoke-RestMethod -Method POST -Uri "$entraLogin/devicecode" -TimeoutSec $entraTimeout -Body @{
    client_id = $entraTools
    scope     = (@($entraScopes | ForEach-Object { "https://graph.microsoft.com/$_" }) + 'offline_access') -join ' '
}
Write-Host "Open $($entraDevice.verification_uri) and enter $($entraDevice.user_code). The code expires in $([int]($entraDevice.expires_in / 60)) minutes."
$entraUntil = (Get-Date).AddSeconds($entraDevice.expires_in)
$entraWait = $entraDevice.interval
do {
    Start-Sleep -Seconds $entraWait
    try {
        $entraToken = Invoke-RestMethod -Method POST -Uri "$entraLogin/token" -TimeoutSec $entraTimeout -SkipHttpErrorCheck -Body @{
            grant_type  = 'urn:ietf:params:oauth:grant-type:device_code'
            client_id   = $entraTools
            device_code = $entraDevice.device_code
        }
    }
    catch {
        # The network failed, not the sign-in: ask again until the code expires.
        $entraToken = [pscustomobject]@{ error = 'authorization_pending' }
    }
    $entraRefusal = $entraToken.PSObject.Properties['error'] ? $entraToken.error : $null
    if ($entraRefusal -eq 'slow_down') { $entraWait += 5 }
} while ($entraRefusal -in 'authorization_pending', 'slow_down' -and (Get-Date) -lt $entraUntil)
if ($entraRefusal) {
    Remove-Variable entraToken
    if ($entraRefusal -in 'authorization_pending', 'slow_down', 'expired_token') { throw 'The code expired before the sign-in was approved. Run this again for another.' }
    throw "Microsoft refused the sign-in: $entraRefusal"
}

try {
    $entraApp = Invoke-EntraGraph POST 'applications' @{
        displayName    = 'NCode Group Bootstrap Session' # Stop-EntraSession.ps1 finds the app by this name.
        signInAudience = 'AzureADMyOrg'
    }
    $entraPrincipal = Invoke-EntraGraph POST 'servicePrincipals' @{ appId = $entraApp.appId }

    $entraResource = (Invoke-EntraGraph GET "servicePrincipals?`$filter=appId eq '00000003-0000-0000-c000-000000000000'&`$select=id,appRoles").value[0]
    foreach ($role in $entraRoles) {
        $roleId = $entraResource.appRoles | Where-Object { $_.value -eq $role -and $_.allowedMemberTypes -contains 'Application' } | ForEach-Object { $_.id }
        if (-not $roleId) { throw "Microsoft Graph has no application permission named $role." }
        $null = Invoke-EntraGraph POST "servicePrincipals/$($entraPrincipal.id)/appRoleAssignments" @{
            principalId = $entraPrincipal.id
            resourceId  = $entraResource.id
            appRoleId   = $roleId
        }
    }

    $entraSecret = Invoke-EntraGraph POST "applications/$($entraApp.id)/addPassword" @{
        passwordCredential = @{
            displayName = 'one session'
            endDateTime = [DateTime]::UtcNow.AddHours(2).ToString('o')
        }
    }
    # The issuer names the tenant by its ID, which the providers need.
    $env:ARM_TENANT_ID = ((Invoke-RestMethod -Method GET -Uri "https://login.microsoftonline.com/$TenantId/v2.0/.well-known/openid-configuration" -TimeoutSec $entraTimeout).issuer -split '/')[3]
    $env:ARM_CLIENT_ID = $entraApp.appId
    $env:ARM_CLIENT_SECRET = $entraSecret.secretText
}
catch {
    $entraFailure = $_
    try { . (Join-Path $PSScriptRoot 'Stop-EntraSession.ps1') }
    catch { Write-Warning "The cleanup failed too: $_" }
    throw $entraFailure
}
finally {
    Remove-Variable entraSecret -ErrorAction Ignore
}

Write-Host 'The session is ready. Microsoft may refuse a new app at first: try again then. Run build/Stop-EntraSession.ps1 when you are done.'
