# 1002. NCode Group has an AWS organization of its own, whose management account runs no workload

- **Status:** Accepted (amended by 1015)
- **Date:** 2026-12-31
- **Deciders:** NCode Group

## Context

The hosted platform keeps its state, backups and secrets in an AWS account
([Identity ADR-1132](https://github.com/NCodeGroup/Identity/blob/main/docs/decisions/1132-platform-infrastructure-code-is-public-on-github-and-its-state-and-backups-live-in-aws.md)).
An organization's management account can't be restricted by its own service control policies, and AWS recommends
using it only for the tasks that need it. NCode Group's operator also runs other AWS organizations, such as a homelab's,
which have nothing to do with NCode Group. AWS Organizations moves an account from one organization to another by direct
transfer: an invitation and its acceptance, with no standalone step between them, and the acceptance can ask for a
one-time code sent to the account's root email.

AWS's default sign-up, labelled "Sign up for AWS (new)", creates an organization that AWS manages, owned by an AWS
Builder ID and with no root user: AWS manages its service control policies, its identity and its Region, and the
Builder ID keeps owning its project accounts even after "Activate advanced features". "Sign up for AWS (advanced)"
creates an account with a root user on its root email, which can create an organization NCode Group controls.

## Decision

1. NCode Group has an AWS organization of its own, separate from every other organization its operator runs.
2. Its management account runs no workload: it holds only what an organization's management account must, such as the
   organization, its policies, billing and the people's sign-in.
3. The platform's existing workload account moves into it by AWS Organizations' direct account transfer.
4. The management account is signed up with "Sign up for AWS (advanced)", and the runbook links that sign-up by name,
   so nobody follows the default flow. It has a root user on its own root email, with MFA.
5. AWS won't reuse an email registered to a closed organization of the default flow as another organization's primary
   email, so such an organization's email is changed before it is closed.

## Options considered

- **Keep the platform's account standalone.** No service control policies, no organization trail and no central
  billing or sign-in. Rejected.
- **Join an organization the operator already runs.** It mixes NCode Group's accounts with ones it doesn't own, and
  that organization's management account would govern NCode Group's. Rejected.
- **The default sign-up.** AWS, not NCode Group, would control the organization's policies and identity, and the
  account would have no root user to own it. Rejected.
- **Chosen:** an organization of NCode Group's own, signed up with the advanced flow, its management account running no
  workload, the platform's account moved in by direct transfer.

## Consequences

- NCode Group's service control policies, trail and budgets cover every account it owns, and nothing else.
- The person's steps are the management account's sign-up, with its email, root password, MFA, payment method and
  phone verification, and the acceptance of the transfer; the runbook writes them out as numbered steps.

## References

- [#2](https://github.com/NCodeGroup/landing-zone/issues/2) decision 1, and the maintainer's comments of 2026-12-31 on
  it.
- AWS: [Compare sign-up options](https://docs.aws.amazon.com/accounts/latest/reference/sign-up-for-aws.html) and
  [Activate advanced AWS features](https://docs.aws.amazon.com/accounts/latest/reference/activate-advanced-features.html).
- AWS: [Best practices for the management account](https://docs.aws.amazon.com/organizations/latest/userguide/orgs_best-practices_mgmt-acct.html).
