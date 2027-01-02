### Added

- `live/cloudflare`, the root for the zones `ncodegroup.com` and `ncodegroup.net` in NCode Group's Cloudflare account, both signed with DNSSEC. The runbook's section 12 applies it, delegates the domains and renews the pipeline's tokens. ([#14](https://github.com/NCodeGroup/landing-zone/issues/14), [ADR-1019](docs/decisions/1019-the-mail-pipeline-changes-dns-and-branding-never-a-domain-or-a-mailbox.md))

### Security

- Each job of the mail pipeline has a Cloudflare token of its own, which reads or changes the records of the two mail zones alone, expires within a year, and is kept encrypted in the audit account where only that job's role reads it. ([#14](https://github.com/NCodeGroup/landing-zone/issues/14), [ADR-1019](docs/decisions/1019-the-mail-pipeline-changes-dns-and-branding-never-a-domain-or-a-mailbox.md))
- A pipeline's GitHub environments, with their branch limit and the owner's approval, are made before the identities that trust them, because GitHub makes an environment without protection when a workflow names one that doesn't exist. ([#14](https://github.com/NCodeGroup/landing-zone/issues/14))
- `live/cloudflare` is applied with a Cloudflare token the owner makes for the session, which expires the next day and works from the owner's IP addresses alone. No token kept on the bastion can make a zone or another token. ([#14](https://github.com/NCodeGroup/landing-zone/issues/14), [ADR-1021](docs/decisions/1021-the-cloudflare-root-applies-with-a-token-made-for-the-session.md))
