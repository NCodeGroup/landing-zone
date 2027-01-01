### Added

- `live/entra`, the root for access to NCode Group's Microsoft 365 tenant: a second, emergency administrator, the tenant's passkey policy, and what its users and guests may do. The runbook's section 10 signs up for the tenant, applies the root and sets up the emergency administrator. ([#14](https://github.com/NCodeGroup/landing-zone/issues/14), [ADR-1018](docs/decisions/1018-the-microsoft-tenants-access-is-a-bootstrap-root.md))

### Security

- In the Microsoft tenant, only administrators approve or register apps and create tenants, and only they and holders of the Guest Inviter role invite guests. The root that sets this is applied with an app that `build/Start-EntraSession.ps1` makes for one session, whose secret expires after two hours and which `build/Stop-EntraSession.ps1` deletes. ([#14](https://github.com/NCodeGroup/landing-zone/issues/14), [ADR-1018](docs/decisions/1018-the-microsoft-tenants-access-is-a-bootstrap-root.md))
