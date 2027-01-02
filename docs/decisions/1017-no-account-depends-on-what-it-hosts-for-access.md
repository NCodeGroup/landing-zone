# 1017. No account depends on what it hosts or controls for access, recovery or repair

- **Status:** Accepted (amended by 1022)
- **Date:** 2027-01-01
- **Deciders:** NCode Group
- **Amends:** 1005

## Context

An account can come to need the very thing it runs. An AWS account whose root email is at a domain hosted in that
account can't receive its password reset once the account is suspended. A DNS provider's login at a domain it serves
fails with that domain's DNS. A sign-in service can't let anyone in to repair the servers it runs on. Each loop is
invisible while everything works, and turns one fault into a lockout. The same loop stops a first setup: the
thing that must exist first needs the thing it creates.

Several records each close one such loop: owner logins are off NCode Group's domains
([ADR-1003](1003-owner-logins-use-recovery-sub-addresses.md)), budget alerts are too
([ADR-1007](1007-budget-alerts-at-every-billing-vendor.md)), the first root's state starts outside the bucket it creates
([ADR-1009](1009-owner-applies-roots-with-short-lived-credentials.md)), and no pipeline applies its own permissions
([ADR-1016](1016-bootstrap-is-applied-by-hand-and-everything-else-by-a-pipeline.md)). None states the rule they share.

## Decision

1. **The rule:** access to an account, its recovery and its repair never depend on anything that account hosts or
   controls, directly or through another account. This covers its login, its contact and alert addresses, its second
   factor, its recovery codes, its break-glass access and the tools that repair it.
2. **The test,** made before an account or a dependency is added: suppose the account is locked, and everything it
   hosts or controls is down. The owner can still sign in, receive the vendor's mail and repair it. When the answer
   needs the account itself, the design changes first.
3. **What it means for each part:**

   | Part | Never | Instead |
   | --- | --- | --- |
   | Owner login, contact and alert addresses | An address at a domain of NCode Group's, whose registration, DNS or mail one of these accounts controls | A sub-address of the recovery mailbox, as ADR-1003 says |
   | The administrator of a mail or directory tenant | A name at a domain the tenant hosts | A name at the vendor's own domain for the tenant, with a contact address outside it |
   | Sign-in to the vendors | An identity provider that runs on them, NCode Group's own product included | Each vendor's own login, or a provider hosted elsewhere |
   | Recovery codes and break-glass credentials | Only in a store that needs the account they open | A copy offline |
   | The recovery mailbox and the password manager | Each needing the other to sign in | A way into each that is kept offline |
   | A first setup | A root or pipeline that needs what it creates | Bootstrap by hand, as ADR-1016 says |

4. **A convenience may use a loop, the last way in may not.** A root may keep its state in the account it manages, and
   people may sign in through a provider, as long as a second way in needs neither. Losing such a state loses no
   access: the resources are imported into a new one.
5. **One identity provider for every vendor,** which [ADR-1005](1005-vendor-sign-in-and-second-owners.md) decision 4
   foresees once a second maintainer joins, is hosted outside the accounts it opens, and each account keeps its own
   break-glass login. This amends that decision.
6. **The break-glass access is tried** once a year, and after each change to a login, an address or a second factor: a
   sign-in with it succeeds, without the usual way in.

## Options considered

- **Leave it to each record.** Each loop is closed where someone noticed it, and the next vendor's isn't. Rejected.
- **No dependency between any two accounts.** It rules out a shared sign-in, a shared DNS provider and one place for
  state, which are safe with a second way in. Rejected.
- **Chosen:** no loop in access, recovery and repair, and a second way in wherever a convenience has one.

## Consequences

- A fault at one vendor, or a lapsed domain, doesn't lock NCode Group out of the accounts that repair it.
- Everything ends at a few things outside NCode Group's infrastructure, the recovery mailbox, the password manager and
  the offline copies, which get the strongest protection.
- NCode Group doesn't use its own identity product to sign in to the accounts that run it.
- A new vendor or a new dependency takes one question more before it is added.

## References

- AWS: [Root user best practices](https://docs.aws.amazon.com/IAM/latest/UserGuide/root-user-best-practices.html).
- Microsoft:
  [Manage emergency access accounts](https://learn.microsoft.com/en-us/entra/identity/role-based-access-control/security-emergency-access).
