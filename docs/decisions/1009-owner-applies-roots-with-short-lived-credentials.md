# 1009. The owner applies the landing zone's roots by hand with short-lived credentials, and their state is encrypted

- **Status:** Accepted (amended by 1011, 1013, 1014, 1016, 1018 and 1021)
- **Date:** 2026-12-31
- **Deciders:** NCode Group

## Context

The landing zone's roots change NCode Group's accounts at every vendor: its organization, its policies and its
people's sign-in. Their changes are rare, and a pipeline that could apply them would hold credentials to every account
at once, in a public repository. The first root has nowhere to keep its state, since the bucket it would use is among
the resources it creates. `identity-platform`'s `live/bootstrap` meets the same problem: its owner applies it by hand,
its state and plans are encrypted with a passphrase, and its state moves into the bucket once the bucket exists.
[ADR-1006](1006-aws-accounts-and-service-control-policies.md) puts the landing zone's state in the audit account.

## Decision

1. **Who applies:** the owner, from their own machine, by hand, once a root's pull request has merged. No workflow
   holds credentials for the landing zone: CI only formats, validates, tests and scans the code, in the `validate`
   workflow.
2. **State before any bucket:** the first root applies with local state, encrypted with a key derived from a
   passphrase (OpenTofu's `pbkdf2` key provider and `aes_gcm`), with encryption enforced for both state and plans. The
   passphrase lives in the owner's password manager, and the state file stays outside the repository. Once that root
   has created the audit account's state bucket and KMS key, its state moves into the bucket.
3. **State after:** every root uses the S3 backend in the audit account, with `use_lockfile`, and an `encryption`
   block that encrypts state and plans with the audit account's KMS key and enforces both.
4. **Credentials, all short-lived and held only in the shell that applies:**
   - AWS: IAM Identity Center sign-in, `aws sso login`, with one-hour sessions;
   - Cloudflare: a custom API token made for the session, expiring the next day and limited to the owner's IP addresses;
   - GitHub: a fine-grained token limited to the organization's administration, expiring the next day;
   - OCI: a session token from `oci session authenticate`;
   - Azure: `az login`, whose tokens expire on their own;
   - Grafana Cloud: an access policy token that expires the next day.

   None is written to a file, and none is a long-lived key.

## Options considered

- **CI applies after merge, through OIDC.** Unattended, but a compromised workflow or a mistaken merge would act on
  every account of the organization at once. Rejected for the landing zone; a product's pipeline keeps applying its own
  roots.
- **State in the platform's state bucket.** Puts the organization's state in a workload account the organization's
  policies bound. Rejected.
- **Encrypted state committed to the repository.** No locking, and the repository is public. Rejected.
- **Chosen:** the owner applies by hand with short-lived credentials, local encrypted state first, then the audit
  account's bucket.

## Consequences

- No long-lived credential to any of NCode Group's accounts exists outside the vendors themselves.
- Applying a root needs the owner at their machine, which suits the landing zone's rate of change; the runbook lists
  each vendor's sign-in for the session.
- Losing the passphrase before the state moves into the bucket loses the first root's state, so the passphrase is
  stored before the first apply.

## References

- [#2](https://github.com/NCodeGroup/landing-zone/issues/2) decision 10.
- `identity-platform`: [live/bootstrap](https://github.com/NCodeGroup/identity-platform/tree/main/live/bootstrap).
- OpenTofu: [State and plan encryption](https://opentofu.org/docs/language/state/encryption/).
