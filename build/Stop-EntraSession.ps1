#!/usr/bin/env pwsh
# Copyright © NCode Group
# SPDX-License-Identifier: Apache-2.0

#requires -version 7
<#
.SYNOPSIS
    Ends the session build/Start-EntraSession.ps1 began: deletes its app, withdraws the sign-in's consent and signs out.
.DESCRIPTION
    Dot-source it in the same shell. It deletes every app named NCode Group Bootstrap Session, so it also clears what an
    interrupted session left. It withdraws the signed-in person's consent and any given for the whole organization. When a
    part fails, it still does the rest, and its error says what to finish by hand.
#>
[CmdletBinding()]
param()

$ErrorActionPreference = 'Stop'
$entraGraph = 'https://graph.microsoft.com/v1.0'
$entraProblems = @()

foreach ($name in 'ARM_TENANT_ID', 'ARM_CLIENT_ID', 'ARM_CLIENT_SECRET') { Remove-Item "Env:$name" -ErrorAction Ignore }

try {
    # The name Start-EntraSession.ps1 gives the app.
    $entraFilter = "`$filter=displayName eq 'NCode Group Bootstrap Session'&`$select=id"
    foreach ($app in (Invoke-MgGraphRequest -Method GET -Uri "$entraGraph/applications?$entraFilter").value) {
        $null = Invoke-MgGraphRequest -Method DELETE -Uri "$entraGraph/applications/$($app.id)"
    }
    $entraLeft = @((Invoke-MgGraphRequest -Method GET -Uri "$entraGraph/applications?$entraFilter").value)
    if ($entraLeft.Count -gt 0) { throw "$($entraLeft.Count) session app(s) remain" }
}
catch { $entraProblems += "Delete each NCode Group Bootstrap Session in the Entra admin center, under App registrations: $_" }

try {
    # Microsoft Graph Command Line Tools, the app the owner's sign-in goes through. Another person's own consent stays.
    $entraMe = (Invoke-MgGraphRequest -Method GET -Uri "$entraGraph/me?`$select=id").id
    $entraTools = (Invoke-MgGraphRequest -Method GET -Uri "$entraGraph/servicePrincipals?`$filter=appId eq '14d82eec-204b-4c2f-b7e8-296a70dab67e'&`$select=id").value
    foreach ($tool in $entraTools) {
        foreach ($grant in (Invoke-MgGraphRequest -Method GET -Uri "$entraGraph/servicePrincipals/$($tool.id)/oauth2PermissionGrants").value) {
            if ($grant.consentType -eq 'AllPrincipals' -or $grant.principalId -eq $entraMe) {
                $null = Invoke-MgGraphRequest -Method DELETE -Uri "$entraGraph/oauth2PermissionGrants/$($grant.id)"
            }
        }
    }
}
catch { $entraProblems += "Withdraw the consent of Microsoft Graph Command Line Tools, under Enterprise applications: $_" }

$null = Disconnect-MgGraph -ErrorAction Ignore
if ($entraProblems) { throw ($entraProblems -join ' ') }

Write-Host 'The session has ended: its app is deleted, its consent is withdrawn and this shell is signed out.'
