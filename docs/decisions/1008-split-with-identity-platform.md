# 1008. The landing zone takes the organization-level resources of identity-platform's bootstrap, and the platform keeps its own

- **Status:** Accepted (amended by 1013)
- **Date:** 2026-12-31
- **Deciders:** NCode Group

## Context

`identity-platform`'s `live/bootstrap` root, which its owner applies by hand, creates what the platform's pipeline
needs before it can run, as its README lists them (read 2026-12-31): the state bucket and its KMS key, the backup
bucket with Object Lock, the KMS key for secrets, the GitHub OIDC provider and the plan and apply roles, the Cloudflare
zones with DNSSEC, CAA, DMARC and Universal SSL off, the scoped Cloudflare tokens written to SSM, the repository's
settings, rulesets and environments, and a monthly AWS budget alert. The Identity repository's bootstrap runbook does
by hand what no API does: the registrar, the GitHub organization's settings, the Cloudflare account, and the AWS
organization, IAM Identity Center and the platform's account.
[ADR-1000](1000-the-landing-zone-covers-every-vendor.md) puts NCode Group's accounts in the landing zone and keeps
workloads in their products' repositories.

## Decision

1. **The landing zone takes** what governs an account rather than serving the platform: the AWS organization, its
   accounts, service control policies, IAM Identity Center and the organization's trail
   ([ADR-1006](1006-aws-accounts-and-service-control-policies.md)); the budgets
   ([ADR-1007](1007-budget-alerts-at-every-billing-vendor.md)), the platform account's monthly budget alert included;
   the GitHub organization's settings, such as its two-factor requirement, member privileges, token policy and Actions
   policy; the Cloudflare account's members and settings; and the registrar account's settings, by runbook.
2. **`identity-platform` keeps** its own resources: the state and backup buckets, its KMS keys, the GitHub OIDC
   provider and its plan and apply roles, the zones of the platform's domains with their DNSSEC, CAA and DMARC records,
   the scoped vendor tokens in SSM, and its repository's settings, rulesets and environments.
3. A resource moves from `live/bootstrap` into a landing zone root by a `removed` block there and an `import` block
   here, never by destroying and creating it again.
4. The Identity repository's text that describes the split, its ADR-1132 decisions 6 and 7, its bootstrap runbook and
   its hosting analysis, is brought in line by a story of its own once this record lands.

## Options considered

- **Move every bootstrap resource here.** The platform's buckets, keys and roles serve one product, which would lose
  control of its own pipeline's identity. Rejected.
- **Move nothing; the landing zone starts empty.** The organization-level resources stay in a product's root, and the
  next product repeats them. Rejected.
- **Chosen:** organization-level resources here, product resources in the product's repository.

## Consequences

- The platform's bootstrap root shrinks to the platform's own resources, and a second product builds on the same
  organization without copying them.
- Each moved resource needs a state move on both sides, planned with the root that takes it.

## References

- [#2](https://github.com/NCodeGroup/landing-zone/issues/2) decision 9.
- `identity-platform`: [live/bootstrap](https://github.com/NCodeGroup/identity-platform/tree/main/live/bootstrap).
- Identity: [platform bootstrap runbook](https://github.com/NCodeGroup/Identity/blob/main/docs/platform-bootstrap.md).
