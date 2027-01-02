# 1018. The Microsoft tenant's access is a bootstrap root, applied with an app that lasts one session

- **Status:** Accepted (amended by 1019)
- **Date:** 2027-01-01
- **Deciders:** NCode Group
- **Amends:** 1009

## Context

NCode Group's Microsoft 365 tenant, `ncodegroup.onmicrosoft.com`, holds a directory, Microsoft Entra ID, that decides
who signs in and what each person and app may do. Changes to it grant access, so they are bootstrap
([ADR-1016](1016-bootstrap-is-applied-by-hand-and-everything-else-by-a-pipeline.md) decision 1). A new tenant starts
open: any user approves and registers apps and creates tenants, and anyone invites guests (read 2027-01-01). It has one
administrator, whose loss of a phone can lock everyone out.

Microsoft has no administrator's API token. Its OpenTofu providers sign in as an app or through Azure's command-line
tools, whose own app can't be given the permission that changes the tenant's policies
([Microsoft Graph](https://learn.microsoft.com/en-us/graph/api/authorizationpolicy-update), read 2027-01-01).

## Decision

1. **The root:** `live/entra` holds the emergency administrator, what users and guests may do, and the passkey policy.
   Each pipeline identity the tenant trusts joins it, with its permissions. Mail, domains, licenses and the sign-in
   page's branding grant no access, so a pipeline applies them.
2. **Security defaults stay on.** They require a second factor of everyone at no charge.
3. **The credential:** an app made for one session. The owner signs in, `build/Start-EntraSession.ps1` makes the app with
   only the permissions the root needs and a secret that expires after two hours, and `build/Stop-EntraSession.ps1`
   deletes it. The secret stays in the shell that applies. This adds Microsoft to
   [ADR-1009](1009-owner-applies-roots-with-short-lived-credentials.md) decision 4's list.
4. **The emergency administrator** is a second Global Administrator at the tenant's own `onmicrosoft.com` domain, with no
   license, used only when the owner's sign-in fails
   ([ADR-1017](1017-no-account-depends-on-what-it-hosts-for-access.md)). Its password and its authenticator's setup key
   are kept offline, on paper, until a hardware security key replaces them. Neither enters the code or the state:
   the account is created with a random password, which the encrypted state keeps and the owner replaces before the first
   sign-in. Microsoft recommends such an account
   ([emergency access accounts](https://learn.microsoft.com/en-us/entra/identity/role-based-access-control/security-emergency-access)).
5. **Branding:** each object people see carries NCode Group's name. Logos and colors come from a release of
   [`NCodeGroup/brand`](https://github.com/NCodeGroup/brand), unaltered.

## Options considered

- **The admin center, by hand.** No app is needed, but nothing records or reviews the settings. Rejected.
- **A lasting bootstrap app.** Simpler to apply, but whoever takes its credential can make themselves an administrator.
  Rejected.
- **Azure's command-line tools.** They sign in as the owner, but can't change the policies. Rejected.
- **Chosen:** a root, applied with an app that exists for one session.

## Consequences

- No credential that can change the tenant's access exists between applies.
- For the length of a session, its app can grant any role, so the owner ends each session at once. A secret that
  outlives a failed cleanup expires after two hours.
- The `microsoft/msgraph` provider has no signature OpenTofu can check, so the lock file's checksums alone pin it.

## References

- [#14](https://github.com/NCodeGroup/landing-zone/issues/14).
- [live/entra](../../live/entra/README.md) and the [runbook](../runbook.md)'s section 10.
