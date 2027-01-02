#!/usr/bin/env pwsh
# Copyright © NCode Group
# SPDX-License-Identifier: Apache-2.0

#requires -version 7

<#
.SYNOPSIS
    Ends the session build/Start-EntraSession.ps1 began: deletes its app, withdraws the sign-in's consent and forgets the
    credentials.
.DESCRIPTION
    Dot-source it in the same shell. It deletes every app named NCode Group Bootstrap Session, so it also clears what an
    interrupted session left: in a new shell, run Start-EntraSession.ps1 first. It withdraws the signed-in person's
    consent and any given for the whole organization. When a part fails, it still does the rest, and its error says what
    to finish by hand.
#>
[CmdletBinding()]
param()

$ErrorActionPreference = 'Stop'
$entraProblems = @()

foreach ($name in 'ARM_TENANT_ID', 'ARM_CLIENT_ID', 'ARM_CLIENT_SECRET') { Remove-Item "Env:$name" -ErrorAction Ignore }

if (-not (Get-Variable entraToken -ErrorAction Ignore)) {
    throw 'This shell holds no session. Dot-source build/Start-EntraSession.ps1 first, which signs in, then run this again.'
}

# The sign-in's token expires before the session's app does.
try {
    $entraToken = Invoke-RestMethod -Method POST -Uri "$entraLogin/token" -TimeoutSec $entraTimeout -Body @{
        grant_type    = 'refresh_token'
        client_id     = $entraTools
        refresh_token = $entraToken.refresh_token
    }
}
catch { Write-Warning "The sign-in could not be renewed: $_" }

try {
    # The name Start-EntraSession.ps1 gives the app.
    $entraFilter = "`$filter=displayName eq 'NCode Group Bootstrap Session'&`$select=id"
    foreach ($app in (Invoke-EntraGraph GET "applications?$entraFilter").value) {
        $null = Invoke-EntraGraph DELETE "applications/$($app.id)"
    }
    $entraLeft = @((Invoke-EntraGraph GET "applications?$entraFilter").value)
    if ($entraLeft.Count -gt 0) { throw "$($entraLeft.Count) session app(s) remain" }
}
catch { $entraProblems += "Delete each NCode Group Bootstrap Session in the Entra admin center, under App registrations: $_" }

try {
    # Another person's own consent stays.
    $entraMe = (Invoke-EntraGraph GET 'me?$select=id').id
    foreach ($tool in (Invoke-EntraGraph GET "servicePrincipals?`$filter=appId eq '$entraTools'&`$select=id").value) {
        foreach ($grant in (Invoke-EntraGraph GET "servicePrincipals/$($tool.id)/oauth2PermissionGrants").value) {
            if ($grant.consentType -eq 'AllPrincipals' -or $grant.principalId -eq $entraMe) {
                $null = Invoke-EntraGraph DELETE "oauth2PermissionGrants/$($grant.id)"
            }
        }
    }
}
catch { $entraProblems += "Withdraw the consent of Microsoft Graph Command Line Tools, under Enterprise applications: $_" }

Remove-Variable entraToken
if ($entraProblems) { throw ($entraProblems -join ' ') }

Write-Host 'The session has ended: its app is deleted, its consent is withdrawn and this shell holds no credential.'
