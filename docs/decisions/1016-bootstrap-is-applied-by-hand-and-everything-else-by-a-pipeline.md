# 1016. Bootstrap is applied by hand, and everything after it by GitHub Actions

- **Status:** Accepted
- **Date:** 2027-01-01
- **Deciders:** NCode Group
- **Amends:** 1001, 1009 and 1011

## Context

[ADR-1009](1009-owner-applies-roots-with-short-lived-credentials.md) decision 1 has the owner apply every landing zone
root by hand and keeps credentials out of every workflow, because one pipeline that could apply them all would act on
every account at once. That holds for the roots that decide who has access. It also makes routine changes, such as a DNS
record or a mail setting, wait for a person at a shell, and nothing applies them the same way twice.

`identity-platform` splits the two: its owner applies `live/bootstrap` by hand, and GitHub Actions applies the rest from
`main`, with short-lived AWS credentials, once the owner approves the run. NCode Group's infrastructure, vendors and
hosted services all follow one strategy.

## Decision

1. **The line:** a change that can grant access, or that can break or widen a pipeline itself, is bootstrap. Everything
   else goes through a pipeline. A root belongs to one side whole, so a root that would hold both is split.
2. **Bootstrap** is a vendor's sign-up, its administrators and sign-in rules, the organization's accounts and
   guardrails, and each pipeline's identity and permissions. The owner signs in, and the apply runs from a shell with
   credentials as ADR-1009 decision 4 says. An agent may run such an apply when the owner asks for it in that session,
   has signed in for it, and has seen what its plan changes. This amends ADR-1009 decision 1 and ADR-1011 decision 7.
3. **The registrar stays bootstrap:** whoever sets a domain's nameservers controls its DNS and its mail, and Porkbun's
   key doesn't expire ([ADR-1013](1013-the-registrar-root-applies-with-a-porkbun-api-key.md)).
4. **A pipeline** works from `main` alone, in two jobs. A pull request's run gets no credential.
   - **Plan** runs with an identity that only reads, and keeps its plan file as the run's artifact.
   - **Apply** never starts by itself. It waits in a GitHub environment that only `main` can use until the owner has
     reviewed that plan and approves the run. It applies that plan file and never makes a plan of its own.

   A bot may review the plan too, but its review never stands in for the owner's. An agent never approves a run,
   whoever's login it uses.
5. **Its credentials** are short-lived and come from the run's OIDC token wherever the vendor accepts one, and the
   vendor trusts that environment alone. Where a vendor accepts only a token, a bootstrap root makes it with an expiry
   date and the least permissions, and keeps it in AWS, where only that root's pipeline identities read it. No
   credential is a GitHub secret when either way works.
6. **Each root has identities of its own,** one that plans and one that applies, which reach that root's state and that
   root's resources. None can change its own permissions or another identity's.
7. **The plan file** is encrypted with the audit account's KMS key before it is uploaded, since anyone can download a
   public repository's artifacts, and it is kept for one day. This amends
   [ADR-1001](1001-the-landing-zone-is-public.md), which allows no upload. The run's public log shows only the address
   of each resource the plan would change and the action, never a value, and it marks each deletion and replacement.
   The owner reads the whole plan from that same file, outside GitHub. A plan that expired, or that OpenTofu refuses
   because the state has changed since, is made and reviewed again.
8. **Bootstrap follows the same order:** the plan is saved to a file, the owner reviews it, and the apply uses that
   file.

## Options considered

- **The owner applies everything by hand.** No workflow holds a credential, but routine changes wait for a person, and
  drift goes unseen. Rejected.
- **An exception for each vendor that needs a pipeline.** Each one is argued again, and the rule is the sum of its
  exceptions. Rejected.
- **A pipeline for bootstrap too.** A compromised workflow or a mistaken merge could then change who has access to every
  account. Rejected.
- **An apply that makes its own plan.** No plan file is kept, but what it applies can differ from what the owner
  reviewed. Rejected.
- **Chosen:** bootstrap by hand, and a pipeline of its own for every other root.

## Consequences

- A routine change is a pull request and an approval, and a scheduled plan can report drift.
- The owner's approval is the safeguard, since agents can merge a clean pull request. GitHub can't tell an agent that
  uses the owner's login from the owner, so decision 4's rule for agents is a rule and not a technical block.
- A compromised pipeline reaches one root's resources, and not the accounts' access.
- OpenTofu refuses a plan file when the state has changed since, but it doesn't notice a change made by hand at the
  vendor. The one-day limit keeps that gap short.
- Each pipeline needs bootstrap work first: its environment, its two identities and their access to the state.

## References

- [ADR-1008](1008-split-with-identity-platform.md): the split with `identity-platform`.
- `identity-platform`:
  [the deploy workflow](https://github.com/NCodeGroup/identity-platform/blob/main/.github/workflows/deploy.yml).
- GitHub: [OpenID Connect](https://docs.github.com/en/actions/concepts/security/openid-connect) and
  [deployment environments](https://docs.github.com/en/actions/concepts/workflows-and-actions/deployment-environments).
