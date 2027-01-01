# 1010. The trail bucket's service control policy exempts the role the landing zone applies through

- **Status:** Accepted (amended by 1012)
- **Date:** 2027-01-01
- **Deciders:** NCode Group
- **Amends:** 1006

## Context

[ADR-1006](1006-aws-accounts-and-service-control-policies.md) decision 5 denies every principal of a member account
stopping, deleting or changing the organization's trail and its bucket. The `bootstrap` root manages the bucket's
settings in `ncode-audit`: its public access block, ownership controls, versioning, encryption and policy
([main.tf](../../live/bootstrap/main.tf)). It reaches that account by assuming `OrganizationAccountAccessRole`, the
role AWS Organizations creates in each account it creates, so the principal of every request it makes there is
`ncode-audit`'s copy of that role, whoever signed in. [#9](https://github.com/NCodeGroup/landing-zone/issues/9) adds
the policy to the root, with the trail and its bucket.

## Decision

The statement of the `ncode-trail` policy that denies deleting the trail bucket and changing its policy, ACL,
ownership controls, public access block, versioning, encryption and lifecycle applies to every principal but
`OrganizationAccountAccessRole` in `ncode-audit`, named by its full ARN with that account's ID, so the role of the
same name in every other member account stays bound. Every other statement of ADR-1006 decision 5 holds as written,
and deleting the trail's log files stays denied to every principal, that role included.

## Options considered

- **No exemption.** Follows decision 5 to the letter, and leaves the root unable to change its own bucket once the
  policy is attached, since a service control policy's deny beats any allow. Rejected.
- **Exempt the administrators' IAM Identity Center role, as for trust anchors.** The administrators reach
  `ncode-audit` through `OrganizationAccountAccessRole`, so the principal of their requests is that role, and the
  exemption would never match. Rejected.
- **Exempt `OrganizationAccountAccessRole` in every account.** AWS Organizations creates that role in each account
  it creates, so the exemption would free every member account's copy of it, while the root applies through
  `ncode-audit`'s alone. Rejected.
- **Chosen:** exempt `ncode-audit`'s role the root applies through, and only for the bucket's settings.

## Consequences

- A role of a member account's workload can't change the trail's bucket, as decision 5 intends.
- Whoever can assume `OrganizationAccountAccessRole` in `ncode-audit`, the management account's administrators, can
  change the bucket's settings but not delete its log files, and the trail records each change.

## References

- [#9](https://github.com/NCodeGroup/landing-zone/issues/9).
- [main.tf](../../live/bootstrap/main.tf): the `member_accounts` policies.
