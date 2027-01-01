# 1015. The platform gets a new AWS account that the landing zone creates, and its old account is closed

- **Status:** Accepted
- **Date:** 2027-01-01
- **Deciders:** NCode Group
- **Amends:** 1002 and 1006

## Context

[ADR-1002](1002-an-aws-organization-of-its-own.md) decision 3 and
[ADR-1006](1006-aws-accounts-and-service-control-policies.md) decision 4 bring the platform's existing AWS account,
`nidentity-platform`, into NCode Group's organization by direct account transfer, so that its state, backups and secrets
stay where they are. Read on 2027-01-01, that account runs no workload, its backup bucket is empty, and it holds only
what `identity-platform`'s roots create: two state files, two KMS keys, the GitHub OIDC provider and its roles, a budget
and four SSM parameters. A transfer has costs of its own. AWS accepts none into an organization less than seven days
old; the organization that holds the account has a policy that denies leaving it; the account's root user has to be set
up by hand; and every resource in it keeps the prefix
[Identity#751](https://github.com/NCodeGroup/Identity/issues/751) replaces, which for a bucket means a new bucket.

## Decision

1. **The account:** `live/bootstrap` creates `ncode-identity`, as it creates `ncode-audit`, with its IAM account alias and
   the administrators' assignment. This amends ADR-1002 decision 3 and ADR-1006 decision 4: no account is transferred.
   What ADR-1006 decision 4 puts in the platform's account, and when production and the lab get accounts of their own,
   stays as it is.
2. **The platform's resources:** `identity-platform`'s roots create them in `ncode-identity`, under the names
   [Identity#751](https://github.com/NCodeGroup/Identity/issues/751) gives them. What lives outside AWS and must not be made twice, such as the GitHub repository's settings, is adopted
   with `import` blocks.
3. **The old account** is closed once the platform's pipeline has run cleanly against `ncode-identity` and nothing
   names the old account. Its closing waits for the owner's word, and AWS keeps a closed account for 90 days, in which
   its support can reopen it.
4. **The root user** of `ncode-identity` gets no password: AWS Organizations creates the account without one, and the
   service control policy `ncode-guardrails` denies the root user every action.

## Options considered

- **Transfer the account.** Keeps the account's ID and its resources, none of which is worth the wait, the root user's
  setup by hand and the later renames. Rejected.
- **Create the account by hand.** No root's code would describe it. Rejected.
- **Chosen:** a new account that the landing zone's code creates, filled by the platform's own code.

## Consequences

- The platform's state starts anew, so its first apply there is a bootstrap apply, and the values its secrets hold are
  made or entered again.
- Until the old account is closed, two accounts exist, and only the new one is changed.
- An account's email can't be used twice, so `<mailbox>+ncode-identity@<domain>` belongs to the new account alone.

## References

- [Runbook](../runbook.md): section 9's steps.
- AWS: [Creating a member account](https://docs.aws.amazon.com/organizations/latest/userguide/orgs_manage_accounts_create.html)
  and [closing a member account](https://docs.aws.amazon.com/organizations/latest/userguide/orgs_manage_accounts_close.html).
