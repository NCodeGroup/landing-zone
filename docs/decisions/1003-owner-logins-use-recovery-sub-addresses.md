# 1003. Each owner account signs in with a unique sub-address of the owner's recovery mailbox

- **Status:** Accepted
- **Date:** 2026-12-31
- **Deciders:** NCode Group

## Context

The accounts that can repair NCode Group's domains, the registrar, the DNS provider, the clouds and GitHub, must stay
reachable when a domain or its DNS breaks. The hosted platform's bootstrap runbook already has them use an off-domain
recovery mailbox the owner controls, never an address at one of the platform's domains. Every AWS account needs a root
email of its own. An email that also signs in to another service ties the two accounts together: a phished or leaked
address points at both.

## Decision

1. Each AWS account's root email is the sub-address of the owner's recovery mailbox named for the account,
   `<mailbox>+<account name>@<domain>`, the management account's included, with the account names
   [ADR-1006](1006-aws-accounts-and-service-control-policies.md) sets, such as `<mailbox>+ncode-audit@<domain>`. It is
   unique to that account, never at one of NCode Group's or the platform's
   domains, and never an address another service uses as a login.
2. The same rule holds for the owner account at every vendor the landing zone covers: the registrar, the DNS provider,
   the clouds, Grafana Cloud, nuget.org, npm, the mail provider and the OpenID Foundation. Each gets a sub-address of
   its own.
3. Where a vendor refuses a sub-address, its owner account uses the recovery mailbox itself, and the runbook says which
   vendor and why.
4. Where the owner is a person's own account, as a GitHub organization's owners are, the person's account keeps its own
   login, and the rule holds for the organization's own contact and billing addresses.
5. These addresses never appear in public text: the runbook names them by placeholder, and the owner's password manager
   holds them.

## Options considered

- **One address for every owner account.** Simpler to remember, but one leak or phish names every account, and AWS
  needs a different root email per account anyway. Rejected.
- **Addresses at NCode Group's own domains.** A broken domain or DNS would cut off the very accounts that repair it.
  Rejected.
- **The rule for AWS only.** The registrar and DNS accounts are the ones a broken domain needs most. Rejected.
- **Chosen:** a unique sub-address of the off-domain recovery mailbox for every owner account.

## Consequences

- A broken domain or mail setup never locks NCode Group out of the accounts that fix it.
- Mail to a sub-address shows which account it concerns, and an address seen somewhere it shouldn't be names one
  account.
- The recovery mailbox becomes the key to every owner account, so it gets the strongest sign-in its provider offers,
  a passkey or a hardware security key.

## References

- [#2](https://github.com/NCodeGroup/landing-zone/issues/2) decisions 2 and 6, and the maintainer's comment of
  2026-12-31 on decision 2.
- The Identity repository's
  [platform bootstrap runbook](https://github.com/NCodeGroup/Identity/blob/main/docs/platform-bootstrap.md#0-before-you-start):
  its recovery email rule.
