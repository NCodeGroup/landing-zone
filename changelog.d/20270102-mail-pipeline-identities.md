### Added

- The identities of the first pipeline, for the root `live/mail`: in `live/bootstrap`, a role in the audit account that plans and one that applies, and in `live/entra`, an app for each. The runbook's section 11 applies them and makes their GitHub environments. ([#14](https://github.com/NCodeGroup/landing-zone/issues/14), [ADR-1019](docs/decisions/1019-the-mail-pipeline-changes-dns-and-branding-never-a-domain-or-a-mailbox.md))

### Security

- Each job of a pipeline signs in to AWS and Microsoft from its own GitHub environment alone, with no stored credential. It reaches its own root's state, its own vendor tokens and the sign-in page's branding, and has no permission over the tenant's domains, mailboxes, users or apps. ([#14](https://github.com/NCodeGroup/landing-zone/issues/14), [ADR-1019](docs/decisions/1019-the-mail-pipeline-changes-dns-and-branding-never-a-domain-or-a-mailbox.md))
