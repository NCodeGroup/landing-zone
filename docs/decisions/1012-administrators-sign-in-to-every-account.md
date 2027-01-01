# 1012. The administrators sign in to every AWS account through IAM Identity Center

- **Status:** Accepted
- **Date:** 2027-01-01
- **Deciders:** NCode Group
- **Amends:** 1010

## Context

[ADR-1005](1005-vendor-sign-in-and-second-owners.md) decision 2 has people sign in to AWS through IAM Identity
Center. An assignment of a group and a permission set to an account lists that account in the access portal for the
group's members, who sign in to it through a role IAM Identity Center makes there, under the path
`/aws-reserved/sso.amazonaws.com/` and with a name that starts with `AWSReservedSSO_`
([IAM Identity Center](https://docs.aws.amazon.com/singlesignon/latest/userguide/using-service-linked-roles.html),
read 2027-01-01). The `bootstrap` root adopts the assignment of the group `administrators`, with the permission set
`AdministratorAccess`, to `ncode-mgmt`, and [ADR-1010](1010-trail-bucket-policy-exempts-the-apply-role.md) has the
administrators reach `ncode-audit` by assuming `OrganizationAccountAccessRole` from there. Every request they make
in a member account then has that shared role as its principal, so the organization trail records the role, not the
administrator's own session, and the service control policies' exemptions for the administrators' IAM Identity
Center role never match there.

## Decision

1. The `bootstrap` root assigns the group `administrators`, with the permission set `AdministratorAccess`, to every
   member account of the organization: one assignment per account, from one list, `member_accounts` in
   [main.tf](../../live/bootstrap/main.tf), which an account that joins the organization extends by one entry. The
   assignment to `ncode-mgmt` keeps its own address in the state, and no apply destroys or replaces it, since every
   apply signs in through it.
2. The root's code alone makes and removes these assignments; the owner makes none of them in the console.
3. OpenTofu keeps reaching `ncode-audit` through `OrganizationAccountAccessRole`, and ADR-1010's exemption stays that
   role's alone. The administrators' direct sign-in to a member account is bound by every service control policy of
   [ADR-1006](1006-aws-accounts-and-service-control-policies.md) decision 5, the trail's included, as every
   principal but that role is, so it gives them no more than the role does.

## Options considered

- **Keep `OrganizationAccountAccessRole` as the administrators' way in.** Needs nothing more, but every session in a
  member account is the same shared role in the trail, and the access portal lists `ncode-mgmt` alone. Rejected.
- **Exempt the administrators' IAM Identity Center role from the trail bucket's policy too.** Lets a direct sign-in
  change the bucket's settings, which no task of theirs needs, since the root applies through
  `OrganizationAccountAccessRole`. Rejected.
- **Chosen:** one assignment per member account, from one list in the root, with the trail's policy as it is.

## Consequences

- The access portal lists every account, and the organization trail names the administrator's own session in each.
- The exemptions of the service control policies `ncode-guardrails` and `ncode-bastion` for the administrators' IAM
  Identity Center role match a direct sign-in, so the administrators change a trust anchor or a revocation list in a
  member account that way.
- Signed in directly, the administrators can't change the trail bucket's settings: an apply of the root, or a
  session through `OrganizationAccountAccessRole`, does.
- An account that joins the organization gets its entry in `member_accounts` in the pull request that brings it in.

## References

- [#28](https://github.com/NCodeGroup/landing-zone/issues/28).
- [ADR-1010](1010-trail-bucket-policy-exempts-the-apply-role.md): The trail bucket's service control policy exempts
  the role the landing zone applies through, kept as it is.

- [main.tf](../../live/bootstrap/main.tf): `member_accounts` and the `administrators_member` assignments.
