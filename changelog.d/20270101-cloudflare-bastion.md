### Added

- The runbook's Cloudflare section opens NCode Group's account under the owner's own login, moves its zones one at a time, and makes, keeps, replaces and revokes the bastion's two Cloudflare tokens. ([ADR-1014](docs/decisions/1014-the-bastion-reads-cloudflare-with-one-token-and-changes-it-with-another.md), [ADR-1003](docs/decisions/1003-owner-logins-use-recovery-sub-addresses.md))

### Security

- The owner's bastion reads NCode Group's Cloudflare account with a read-only token, and changes its zones only with a second one that nothing loads by itself. Neither token makes API tokens, changes members, adds zones or reads a secret value, and both expire after a year. Both work from any address. ([ADR-1014](docs/decisions/1014-the-bastion-reads-cloudflare-with-one-token-and-changes-it-with-another.md))
