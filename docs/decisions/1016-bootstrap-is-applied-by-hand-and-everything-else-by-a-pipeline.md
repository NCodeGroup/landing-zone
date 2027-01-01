# 1016. Bootstrap is applied by hand, and everything after it by GitHub Actions

- **Status:** Accepted
- **Date:** 2027-01-01
- **Deciders:** NCode Group
- **Amends:** 1009 and 1011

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
4. **A pipeline** applies a root from `main` alone, in a GitHub environment that only `main` can use and whose runs wait
   for the owner's approval. A pull request's run gets no credential. An agent never approves a run, whoever's login it
   uses.
5. **Its credentials** are short-lived and come from the run's OIDC token wherever the vendor accepts one, and the
   vendor trusts that environment alone. Where a vendor accepts only a token, a bootstrap root makes it with an expiry
   date and the least permissions, and keeps it in AWS, where only that root's pipeline role reads it. No credential is
   a GitHub secret when either way works.
6. **Each root has an identity of its own,** which reaches that root's state and that root's resources. None can change
   its own permissions or another identity's.
7. **What a run shows:** the address of each resource it would change and the action, never a value, since the log is
   public ([ADR-1001](1001-the-landing-zone-is-public.md)). The owner reads the full plan outside GitHub before
   approving. The apply stops when its own plan lists anything the approved list doesn't.

## Options considered

- **The owner applies everything by hand.** No workflow holds a credential, but routine changes wait for a person, and
  drift goes unseen. Rejected.
- **An exception for each vendor that needs a pipeline.** Each one is argued again, and the rule is the sum of its
  exceptions. Rejected.
- **A pipeline for bootstrap too.** A compromised workflow or a mistaken merge could then change who has access to every
  account. Rejected.
- **Chosen:** bootstrap by hand, and a pipeline of its own for every other root.

## Consequences

- A routine change is a pull request and an approval, and a scheduled plan can report drift.
- The owner's approval is the safeguard, since agents can merge a clean pull request. GitHub can't tell an agent that
  uses the owner's login from the owner, so decision 4's rule for agents is a rule and not a technical block.
- A compromised pipeline reaches one root's resources, and not the accounts' access.
- Each pipeline needs bootstrap work first: its environment, its identity and its role for the state.

## References

- [ADR-1008](1008-split-with-identity-platform.md): the split with `identity-platform`.
- `identity-platform`:
  [the deploy workflow](https://github.com/NCodeGroup/identity-platform/blob/main/.github/workflows/deploy.yml).
- GitHub: [OpenID Connect](https://docs.github.com/en/actions/concepts/security/openid-connect) and
  [deployment environments](https://docs.github.com/en/actions/concepts/workflows-and-actions/deployment-environments).
