# 1001. The landing zone's code, decisions and issues live in the public NCodeGroup/landing-zone repository

- **Status:** Accepted (amended by 1016)
- **Date:** 2026-12-31
- **Deciders:** NCode Group

## Context

The landing zone ([ADR-1000](1000-the-landing-zone-covers-every-vendor.md), the landing zone's scope) needs a home
for its code and its decision records. The hosted platform's infrastructure code is public, for the transparency
[Identity ADR-1132](https://github.com/NCodeGroup/Identity/blob/main/docs/decisions/1132-platform-infrastructure-code-is-public-on-github-and-its-state-and-backups-live-in-aws.md)
gives as its reason: publishing how infrastructure is built is stronger evidence than asserting it, and most of what it
describes is observable anyway. That record also names the real risks of public infrastructure code: committed
secrets, untrusted pull requests that run with credentials, plans in public logs, and operator-specific details.
`identity-platform` records no decisions of its own: the product's and the platform's decisions live in the Identity
repository, as
[Identity ADR-1502](https://github.com/NCodeGroup/Identity/blob/main/docs/decisions/1502-code-a-self-hoster-could-use-is-public-and-identity-holds-the-products-and-platforms-decisions.md)
decides.

## Decision

The landing zone's code, its decision records and its issues live in `NCodeGroup/landing-zone`, which is public. It
keeps its own decisions and issues, unlike `identity-platform`, because they cover all of NCode Group rather than one
product. Epics that span repositories, and planning that isn't public, stay in the organization's private planning
repository, which `AGENTS.md`'s Landing section names.

It keeps Identity ADR-1132's guardrails for a public infrastructure repository:

- No secret is committed: GitHub's secret scanning with push protection, and a `gitleaks` pre-commit hook.
- Untrusted code never runs with credentials: a fork's pull request gets no secret and no cloud role, no workflow uses
  `pull_request_target` to check out a pull request's code, and an outside contributor's workflows wait for approval.
- Nothing sensitive is published: state and plans are encrypted client-side, with encryption enforced, and a plan is
  never posted to a pull request, uploaded or printed to a public log.
- Operator-specific values, such as account IDs, root emails, IP addresses and contacts, stay out of the code and of
  every public text, issues and pull requests included.
- Changes reach `main` only through pull requests whose required checks include `validate` and its Configuration scan
  check.

## Options considered

- **A private repository.** It hides an organization's layout that is mostly observable, and loses the transparency
  Identity ADR-1132 values. Rejected.
- **A folder of `identity-platform`.** It holds one product's infrastructure, and the landing zone serves every
  product and the organization itself. Rejected.
- **Decisions in the Identity repository, as the platform's are.** They aren't the product's decisions. Rejected.
- **Chosen:** a public repository of its own, with its own decisions and issues, under Identity ADR-1132's guardrails.

## Consequences

- Anyone can read how NCode Group's accounts are governed; credentials, state, plans and operator-specific values stay
  private.
- Text about an unannounced change, such as a security gap or the order gaps get closed in, goes in the private
  planning repository, never here.
- The repository's own tooling enforces the guardrails it can: `.gitignore`, the pre-commit hooks and the `validate`
  workflow.

## References

- [#2](https://github.com/NCodeGroup/landing-zone/issues/2) decision 3.
- [#3](https://github.com/NCodeGroup/landing-zone/issues/3): the repository's OpenTofu tooling and guardrails.
