# 1020. The bastion's change token gets two more permissions for one apply of the Cloudflare root

- **Status:** Superseded by 1021
- **Date:** 2027-01-02
- **Deciders:** NCode Group
- **Amends:** 1014

## Context

`live/cloudflare` creates NCode Group's mail zones and the mail pipeline's API tokens, so its apply needs two permissions,
*Zone: Write* and *Account API Tokens: Write*. [ADR-1014](1014-the-bastion-reads-cloudflare-with-one-token-and-changes-it-with-another.md)
keeps both from the bastion's tokens, in its decision 4, and has the owner make a token for each session instead, in its
decision 5. Making one means choosing its permissions, entering its value and deleting it again, for an apply that runs
about once a year. Editing a token's permissions leaves its value as it is.

## Decision

1. **On the bastion, `live/cloudflare` applies with `ncode-bastion-change`.** The owner adds *Zone: Write* and *Account API
   Tokens: Write* to it on Cloudflare's website for one apply, and removes both right after. This amends ADR-1014
   decisions 4 and 5 for that root and that time alone.
2. **The plan uses `ncode-bastion-read`,** and the owner reviews it before adding the permissions, so the token holds them
   only while the apply runs.
3. **After each apply,** the owner or an agent checks that both permissions are gone, and that the account lists no token
   that nobody expects.
4. **Any other machine** uses a token made for the session, as ADR-1009 decision 4 says.

## Options considered

- **A token for the session.** It expires by itself when its deletion is forgotten. Kept for other machines, and not
  chosen for the bastion, because the owner finds editing a token that is already there easier.
- **Both permissions for good.** No step for the owner, but whoever takes the token's file could make tokens with any
  permission until the token expires. Rejected.
- **Chosen:** both permissions for one apply.

## Consequences

- The owner enters no secret for this apply.
- While the token holds the permissions, whoever has its file can make further tokens, which outlast their removal. That
  is why decision 3 checks the account's tokens.
- Nothing removes the permissions by itself: when the owner forgets, they stay until the token expires.

## References

- [Runbook](../runbook.md): section 12's steps.
- Cloudflare: [API token permissions](https://developers.cloudflare.com/fundamentals/api/reference/permissions/).
