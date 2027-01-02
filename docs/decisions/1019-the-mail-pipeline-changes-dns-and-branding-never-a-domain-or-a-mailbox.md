# 1019. The mail pipeline changes DNS and branding, never a domain or a mailbox

- **Status:** Accepted
- **Date:** 2027-01-02
- **Deciders:** NCode Group
- **Amends:** 1018

## Context

[ADR-1016](1016-bootstrap-is-applied-by-hand-and-everything-else-by-a-pipeline.md) gives each root outside bootstrap a
pipeline with identities that can't grant access. [ADR-1018](1018-the-microsoft-tenants-access-is-a-bootstrap-root.md)
decision 1 counts mail, domains and licenses among what a pipeline applies. Two of Microsoft's permissions grant more
than their names say (read 2027-01-02):

- `Domain.ReadWrite.All`, which adds a domain, also
  [sets who signs in the domain's users](https://learn.microsoft.com/en-us/graph/api/domain-post-federationconfiguration).
  Whoever holds it can sign in as any of them.
- Exchange Online takes an app's changes to mail settings through the
  [Exchange Administrator role or one like it](https://learn.microsoft.com/en-us/powershell/exchange/app-only-auth-powershell-v2),
  which can also open a mailbox to another person.

## Decision

1. **The mail pipeline** applies the root `live/mail`: the DNS records of NCode Group's mail domains at Cloudflare, and the
   branding of the Microsoft tenant's sign-in page.
2. **Bootstrap keeps** the tenant's domains, its users and licenses, and Exchange Online's settings, such as turning a
   domain's DKIM signing on. This amends ADR-1018 decision 1.
3. **Two GitHub environments,** both for `main` alone: `mail-plan`, whose jobs start by themselves, and `mail`, whose jobs
   wait for the owner's approval. A later pipeline's are named the same way.
4. **AWS:** `live/bootstrap` gives each job a role in `ncode-audit` that its environment alone can assume. It reaches
   the root's own state and its own vendor tokens, and only the role that applies can write the state.
5. **Microsoft:** `live/entra` gives each job an app that its environment alone signs in as, with no stored credential.
   The app that plans reads the branding, and the one that applies changes it. Neither has another permission.
6. **Cloudflare** accepts only tokens, so a bootstrap root makes one for each job, for those zones' records alone, and
   keeps it in the audit account's Parameter Store, where only that job's role reads it.

## Options considered

- **One pipeline for everything of the tenant's.** Every change is a pull request and an approval, but a compromised run
  could sign in as anyone. Rejected.
- **No pipeline for the tenant.** DNS alone has one, and a change to the branding needs a bootstrap session. Rejected.
- **Chosen:** a pipeline for what grants no access, and bootstrap for the rest.

## Consequences

- A compromised mail pipeline can redirect or stop mail to these domains and change what the sign-in page shows. It can't
  sign in as anyone or read a mailbox. No vendor's login depends on these domains
  ([ADR-1017](1017-no-account-depends-on-what-it-hosts-for-access.md)).
- Adding a mail domain takes a bootstrap session, which is rare.
- A bootstrap session's app also manages apps and their permissions, which making the pipeline's apps takes. It could
  already grant any role, so its reach is the one ADR-1018 accepts for the length of a session.

## References

- [#14](https://github.com/NCodeGroup/landing-zone/issues/14).
- [live/bootstrap](../../live/bootstrap/README.md), [live/entra](../../live/entra/README.md) and the
  [runbook](../runbook.md)'s section 11.
