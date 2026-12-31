# 1000. The landing zone is NCode Group's account layer at every vendor, as code where the vendor's API allows

- **Status:** Accepted
- **Date:** 2026-12-31
- **Deciders:** NCode Group

## Context

NCode Group holds accounts at many vendors: clouds for its clusters, a domain registrar, a DNS provider, mail
providers, package registries, an observability service and a certification body. Each account has an owner, a way
people sign in, guardrails, an audit trail and a bill. Products, such as the hosted NCode.Identity platform in
[`NCodeGroup/identity-platform`](https://github.com/NCodeGroup/identity-platform), build their workloads inside those
accounts, and no product's repository can own an account that several products, or the organization itself, share.

## Decision

The landing zone is NCode Group's organization-level layer at every vendor it uses. For each vendor it holds:

- the account NCode Group owns, and who owns and administers it;
- how people sign in, with MFA and break-glass access;
- the account's guardrails, audit trail and budget.

Each vendor's part is code where the vendor's API allows, and numbered manual steps in the landing zone's runbook where
it doesn't. Workloads stay in their products' repositories: the hosted platform's clusters, buckets and zones are
`identity-platform`'s.

| Vendor | What NCode Group uses it for |
| --- | --- |
| AWS | The state, backups and secrets of its products' infrastructure |
| OCI, Akamai and Azure | Clusters |
| Cloudflare | DNS and inbound mail |
| The domain registrar | NCode Group's domains |
| GitHub | The organization, GHCR and GitHub Apps |
| Grafana Cloud | Observability |
| nuget.org and npm | The `NCode` package ID prefix and the `@ncodegroup` scope |
| The mail provider | NCode Group's own addresses |
| The OpenID Foundation | The certification account |

A vendor NCode Group adds gets the same three parts before a product builds on it.

## Options considered

- **Each product owns its vendor accounts.** Simple while there is one product, but an account that several products
  or the organization share, such as GitHub or the registrar, has no owner, and every product repeats its sign-in and
  budget rules. Rejected.
- **One cloud's landing zone, such as AWS Control Tower.** It governs AWS and leaves every other vendor, where most of
  NCode Group's accounts are, ungoverned. Rejected.
- **Chosen:** one layer across every vendor, code where an API allows and a runbook where none does.

## Consequences

- Every vendor account has one place that says who owns it, how people sign in and what guards it.
- A product's repository builds only its own resources, inside accounts the landing zone provides.
- What no API does, such as signing up or proving identity, stays manual, and the runbook numbers those steps so they
  can be followed and checked.

## References

- [#2](https://github.com/NCodeGroup/landing-zone/issues/2): the decisions the landing zone builds on.
