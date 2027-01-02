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
    'Policy.Read.All'
    'Policy.ReadWrite.AuthenticationMethod'
    'Policy.ReadWrite.Authorization'
    'RoleManagement.ReadWrite.Directory'
    'User.ReadWrite.All'
)
$entraScopes = @('Application.ReadWrite.All', 'AppRoleAssignment.ReadWrite.All', 'DelegatedPermissionGrant.ReadWrite.All', 'User.Read')
$entraGraph = 'https://graph.microsoft.com/v1.0'

Connect-MgGraph -TenantId $TenantId -Scopes $entraScopes -UseDeviceCode -ContextScope Process -NoWelcome

try {
    $entraApp = Invoke-MgGraphRequest -Method POST -Uri "$entraGraph/applications" -Body @{
        displayName    = 'NCode Group Bootstrap Session' # Stop-EntraSession.ps1 finds the app by this name.
        signInAudience = 'AzureADMyOrg'
    }
    $entraPrincipal = Invoke-MgGraphRequest -Method POST -Uri "$entraGraph/servicePrincipals" -Body @{ appId = $entraApp.appId }

    $entraResource = (Invoke-MgGraphRequest -Method GET -Uri "$entraGraph/servicePrincipals?`$filter=appId eq '00000003-0000-0000-c000-000000000000'&`$select=id,appRoles").value[0]
    foreach ($role in $entraRoles) {
        $roleId = $entraResource.appRoles | Where-Object { $_.value -eq $role -and $_.allowedMemberTypes -contains 'Application' } | ForEach-Object { $_.id }
        if (-not $roleId) { throw "Microsoft Graph has no application permission named $role." }
        $null = Invoke-MgGraphRequest -Method POST -Uri "$entraGraph/servicePrincipals/$($entraPrincipal.id)/appRoleAssignments" -Body @{
            principalId = $entraPrincipal.id
            resourceId  = $entraResource.id
            appRoleId   = $roleId
        }
    }

    $entraSecret = Invoke-MgGraphRequest -Method POST -Uri "$entraGraph/applications/$($entraApp.id)/addPassword" -Body @{
        passwordCredential = @{
            displayName = 'one session'
            endDateTime = [DateTime]::UtcNow.AddHours(2).ToString('o')
        }
    }
    $env:ARM_TENANT_ID = (Get-MgContext).TenantId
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
