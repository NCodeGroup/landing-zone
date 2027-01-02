# Architecture

[//]: # "Maintainers: describe the components, as a diagram and a table (Component, Role), and the rules the design
keeps."

How landing-zone is built. [assurance-case.md](assurance-case.md) explains why the design meets its security
requirements.

## Components

| Component | Role |
| --- | --- |
| [`live/bootstrap`](../live/bootstrap/README.md) | The first OpenTofu root: NCode Group's AWS organization with its service control policies, trail and budget, the `ncode-audit` account, the bucket and KMS key in it that hold the landing zone's state, the administrators' IAM Identity Center sign-in, and the bastion's IAM Roles Anywhere identity and its roles in every account, and each pipeline's roles |
| [`live/registrar`](../live/registrar/README.md) | The root of NCode Group's domains at Porkbun, the registrar: each domain's nameservers and DS records, set through Porkbun's API with a key limited to the `domains` permission |
| [`live/entra`](../live/entra/README.md) | The root for access to NCode Group's Microsoft 365 tenant: its emergency administrator, its passkey policy, what its users and guests may do, its mail domains, and the app each pipeline signs in as |
| [`live/cloudflare`](../live/cloudflare/README.md) | The root of NCode Group's mail zones at Cloudflare, and of the token each job of the mail pipeline manages their records with |
| [`live/mail`](../live/mail/README.md) | The root of the mail domains' DNS records and of the branding of the Microsoft tenant's sign-in page, which the workflow [`mail.yml`](../.github/workflows/mail.yml) applies once the owner approves its plan |
| [runbook.md](runbook.md) | The numbered manual steps: the roots' applies, and what no vendor's API does, each with who does it and how to check it |
| `build/` and the `validate` workflow | The checks of every root under `live/`: format, enforced encryption, init, validate, tests with mocked providers, generated docs and the configuration scan |

## Design Rules

- Decisions the design rests on are recorded in [decisions/](decisions/README.md).
- No account depends on what it hosts or controls for its login, recovery or repair
  ([ADR-1017](decisions/1017-no-account-depends-on-what-it-hosts-for-access.md)).
- The owner's bastion reads every account, and changes a workload account only within guardrails, with one-hour
  credentials from IAM Roles Anywhere and no sign-in; secret values stay out of its reach
  ([ADR-1011](decisions/1011-the-bastion-reads-without-a-sign-in.md)).
- Bootstrap, every change that can grant access or widen a pipeline, is applied from a shell with the owner's sign-in
  and short-lived credentials. Every other root is applied by a GitHub Actions pipeline of its own, from `main` alone:
  the owner reviews the plan file and approves the run, and the apply uses that same file
  ([ADR-1016](decisions/1016-bootstrap-is-applied-by-hand-and-everything-else-by-a-pipeline.md),
  [ADR-1009](decisions/1009-owner-applies-roots-with-short-lived-credentials.md)). Every root above but
  `live/mail` is bootstrap, and no workflow holds a credential for one.

## Build and Release

CI (`.github/workflows/ci.yml`) runs on every pull request, and runs the project's build and test commands; the
`validate` workflow (`.github/workflows/validate.yml`) runs the OpenTofu checks. Releases are tagged when `AGENTS.md`'s
Landing section sets `release: tag`, and published too with `tag+release`, as
[ADR-0016](decisions/project-template/0016-releases-are-tagged-and-published-when-their-pull-request-merges.md)
records.
