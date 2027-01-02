### Added

- `live/mail`, the root for the mail records of `ncodegroup.com` and `ncodegroup.net`: MX, SPF, DKIM, DMARC and autodiscover, and the record by which Microsoft verifies each domain's owner. The `mail` workflow plans it after each change on `main` and applies that same plan once the owner approves, and a daily run fails when the live records differ. The runbook's section 13 has the steps. ([#14](https://github.com/NCodeGroup/landing-zone/issues/14), [ADR-1016](docs/decisions/1016-bootstrap-is-applied-by-hand-and-everything-else-by-a-pipeline.md))
- `build/Show-Plan.ps1`, which prints the whole plan a pipeline's run waits to apply. ([#14](https://github.com/NCodeGroup/landing-zone/issues/14))

### Security

- The DMARC policy of both mail domains has receivers refuse mail that only claims to come from them. ([#14](https://github.com/NCodeGroup/landing-zone/issues/14))
- The mail pipeline's public log shows only each resource's address and action. Its plan file is encrypted with the audit account's key and deleted after a day. ([#14](https://github.com/NCodeGroup/landing-zone/issues/14), [ADR-1016](docs/decisions/1016-bootstrap-is-applied-by-hand-and-everything-else-by-a-pipeline.md))
