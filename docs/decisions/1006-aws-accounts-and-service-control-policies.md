# 1006. NCode Group's AWS organization has a management, an audit and a platform account, bounded by service control policies

- **Status:** Accepted (amended by 1010, 1011 and 1015)
- **Date:** 2026-12-31
- **Deciders:** NCode Group

## Context

[ADR-1002](1002-an-aws-organization-of-its-own.md) gives NCode Group an AWS organization whose management account runs
no workload. The hosted platform's AWS account holds its state, backups and secrets for both production and the lab,
whose clusters run at other vendors. The Identity repository's
[Identity#751](https://github.com/NCodeGroup/Identity/issues/751) names the platform's AWS resources for its domain
with a prefix of their own, which stays inside the account. The lab host gets its KMS root key through an IAM Roles Anywhere trust anchor made by hand
([Identity#1351](https://github.com/NCodeGroup/Identity/issues/1351)), which relies on no pipeline role being able to
make another. [Service control policies](https://docs.aws.amazon.com/organizations/latest/userguide/orgs_manage_policies_scps.html)
bound every member account, never the management account. Costs, read 2026-12-31: an AWS account costs nothing of its
own; CloudTrail delivers the first copy of management events to S3 at no charge, and a further copy costs $2.00 per
100,000 events ([CloudTrail pricing](https://aws.amazon.com/cloudtrail/pricing/)); a KMS key costs about $1 a month.

## Decision

1. **Names:** every account is named `<organization>-<purpose>`, and its IAM account alias is the same name. Each
   account's root email is the recovery mailbox's sub-address named for the account, `<mailbox>+<account name>@<domain>`,
   as [ADR-1003](1003-owner-logins-use-recovery-sub-addresses.md) says, the management account's included. The names
   follow the organization, never a product's resource prefix, so the resources inside an account can keep that prefix.
2. **Management account:** `ncode-mgmt`: the organization, its service control policies, billing and the organization's budget, and
   IAM Identity Center. It runs no workload, and its root user is the break-glass access.
3. **Audit account:** `ncode-audit`: holds the organization's CloudTrail trail, of every account's management events in every
   Region, delivered once to a bucket only CloudTrail writes, and the landing zone's own OpenTofu state. No workload
   and no pipeline writes to it.
4. **Platform account:** `ncode-identity`: the platform's existing account, moved in by direct transfer. It holds both
   production's and the lab's state, backups and secrets, since neither runs compute in AWS. Production and the lab
   each get an account of their own, `ncode-identity-prod` and `ncode-identity-lab`, once either runs a workload in AWS.
5. **Service control policies,** attached to every member account:
   - deny leaving the organization;
   - deny the root user every action;
   - deny stopping, deleting or changing the organization's trail and its bucket;
   - deny creating an IAM user or an access key, since people sign in through IAM Identity Center and pipelines through
     OIDC;
   - deny every action outside the Regions NCode Group uses, except the global services;
   - deny creating, changing or deleting an IAM Roles Anywhere trust anchor to every principal but the administrators'
     IAM Identity Center role, so no pipeline role can add one.

## Options considered

- **No audit account; each account keeps its own trail.** Saves one account, which costs nothing, and leaves each
  account's trail to that account's own administrators. Rejected: an organization trail in an account no workload
  writes to is the audit trail a compromised workload can't erase, at the price of a bucket's storage.
- **An account each for production and the lab from the start.** More isolation, for an AWS footprint of a few buckets
  and keys that serve clusters elsewhere. Deferred until either runs a workload in AWS.
- **The landing zone's state in the management account.** Puts a resource where AWS recommends none. Rejected.
- **Chosen:** management, audit and platform accounts, with policies that keep any member account from leaving,
  erasing the trail, minting long-lived credentials or adding a trust anchor.

## Consequences

- The organization trail and the landing zone's state survive a compromise of the platform account.
- The audit account costs its trail bucket's storage and its keys, an estimated $1 to $2 a month.
- A service control policy that denies too much blocks a pipeline at once, so each one is tested against the roles it
  bounds before it is attached.

## References

- [#2](https://github.com/NCodeGroup/landing-zone/issues/2) decision 7.
- AWS: [CloudTrail pricing](https://aws.amazon.com/cloudtrail/pricing/).
- AWS: [Service control policies](https://docs.aws.amazon.com/organizations/latest/userguide/orgs_manage_policies_scps.html).
