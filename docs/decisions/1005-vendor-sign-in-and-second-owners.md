# 1005. People sign in to each vendor with its own login and a passkey, and a second owner gets a login of their own

- **Status:** Accepted (amended by 1017)
- **Date:** 2026-12-31
- **Deciders:** NCode Group

## Context

One person operates every NCode Group account. An identity provider that federates sign-in to each vendor is one more
account whose loss or compromise opens, or locks, every vendor at once, and several vendors offer single sign-on only
on paid plans: GitHub, for one, offers SAML single sign-on for an organization only with GitHub Enterprise Cloud.
Phishing-resistant MFA, a passkey or a hardware security key, is what the owner accounts need most. `GOVERNANCE.md` in
the Identity repository names the second owner the GitHub organization and the `NCode` prefix on nuget.org need for
access continuity.

## Decision

1. While one person operates everything, people sign in to each vendor with the vendor's own login and a passkey or a
   hardware security key, wherever the vendor offers one, and MFA is required on every owner and administrator account.
   An authenticator app's code is a backup only, and recovery codes are stored offline.
2. Where a vendor has its own sign-in for its accounts, as AWS has IAM Identity Center, people sign in through it, and
   no vendor account has a user or an access key for a person.
3. Break-glass access is each account's owner or root credentials, with their MFA, kept offline and used only when the
   usual sign-in fails. In AWS it is the management account's root user.
4. Once a second maintainer joins, one identity provider federates sign-in to each vendor that offers single sign-on on
   the plan NCode Group pays for, and every other vendor keeps its own login.
5. A second owner is added at each vendor as an owner with a login of their own, never by sharing the first owner's: a
   GitHub organization owner, an owner of the `NCode` prefix's account on nuget.org and of the `@ncodegroup` scope's
   organization on npm, a member of the AWS administrators' group, and the same at each other vendor. Where a vendor
   allows only one owner, the runbook says how the second takes it over.

## Options considered

- **One identity provider from the start.** One place to manage sign-in, but for one person it adds an account that can
  lock out every vendor, and it costs paid plans at several vendors. Rejected while one person operates everything.
- **Shared owner credentials for a second owner.** No per-vendor setup, but no audit trail can tell the two apart, and
  one leak exposes both. Rejected.
- **Chosen:** each vendor's own login with a passkey while one person operates everything, one identity provider once
  a second maintainer joins, and a login of their own for every owner.

## Consequences

- Every sign-in is phishing-resistant wherever the vendor allows, and no vendor depends on another for sign-in.
- Adding the second maintainer is a list of per-vendor steps, which the runbook numbers, followed by the identity
  provider's setup.
- Path-scoped code-owner review in the Identity repository waits for that second maintainer too.

## References

- [#2](https://github.com/NCodeGroup/landing-zone/issues/2) decision 5.
- Identity: [GOVERNANCE.md](https://github.com/NCodeGroup/Identity/blob/main/GOVERNANCE.md#continuity) and
  [Identity#880](https://github.com/NCodeGroup/Identity/issues/880).
- GitHub: [About identity and access management with SAML single sign-on](https://docs.github.com/en/enterprise-cloud@latest/organizations/managing-saml-single-sign-on-for-your-organization/about-identity-and-access-management-with-saml-single-sign-on).
