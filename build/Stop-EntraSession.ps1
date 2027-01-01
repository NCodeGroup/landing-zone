#!/usr/bin/env pwsh
# Copyright © NCode Group
# SPDX-License-Identifier: Apache-2.0

#requires -version 7
<#
.SYNOPSIS
    Ends the session build/Start-EntraSession.ps1 began: deletes its app, withdraws the sign-in's consent and signs out.
.DESCRIPTION
    Dot-source it in the same shell. It deletes every app named NCode Group Bootstrap Session, so it also clears what an
    interrupted session left. It fails when an app remains, and the owner then deletes it in the Entra admin center.
#>
[CmdletBinding()]
param()

$ErrorActionPreference = 'Stop'
$entraGraph = 'https://graph.microsoft.com/v1.0'

foreach ($name in 'ARM_TENANT_ID', 'ARM_CLIENT_ID', 'ARM_CLIENT_SECRET', 'NCODE_ENTRA_SESSION_APP') {
    Remove-Item "Env:$name" -ErrorAction Ignore
}

try {
    $entraFilter = "`$filter=displayName eq 'NCode Group Bootstrap Session'&`$select=id"
    foreach ($app in (Invoke-MgGraphRequest -Method GET -Uri "$entraGraph/applications?$entraFilter").value) {
        $null = Invoke-MgGraphRequest -Method DELETE -Uri "$entraGraph/applications/$($app.id)"
    }
    $entraLeft = @((Invoke-MgGraphRequest -Method GET -Uri "$entraGraph/applications?$entraFilter").value)
    if ($entraLeft.Count -gt 0) { throw "$($entraLeft.Count) session app(s) remain: delete them in the Entra admin center, under App registrations." }

    # Microsoft Graph Command Line Tools, the app the owner's own sign-in goes through.
    $entraTools = (Invoke-MgGraphRequest -Method GET -Uri "$entraGraph/servicePrincipals?`$filter=appId eq '14d82eec-204b-4c2f-b7e8-296a70dab67e'&`$select=id").value
    foreach ($tool in $entraTools) {
        foreach ($grant in (Invoke-MgGraphRequest -Method GET -Uri "$entraGraph/servicePrincipals/$($tool.id)/oauth2PermissionGrants").value) {
            $null = Invoke-MgGraphRequest -Method DELETE -Uri "$entraGraph/oauth2PermissionGrants/$($grant.id)"
        }
    }
}
finally {
    $null = Disconnect-MgGraph -ErrorAction Ignore
}

Write-Host 'The session has ended: its app is deleted, its consent is withdrawn and this shell is signed out.'
