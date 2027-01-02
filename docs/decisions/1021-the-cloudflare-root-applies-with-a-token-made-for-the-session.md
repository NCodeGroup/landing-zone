# 1021. The Cloudflare root applies with a token the owner makes for the session under their own profile

- **Status:** Accepted
- **Date:** 2027-01-02
- **Deciders:** NCode Group
- **Supersedes:** 1020
- **Amends:** 1009 and 1014

## Context

`live/cloudflare` creates zones and API tokens, so its apply needs *Zone: Write* and *Account API Tokens: Write*.
[ADR-1020](1020-the-bastions-change-token-gets-two-more-permissions-for-one-apply.md) lends both to the bastion's change
token for one apply. Cloudflare doesn't offer *Account API Tokens: Write* to a token an account owns: its API lists that
permission with `is_selectable` false, and its website refuses to add it to one (tested 2027-01-02). The bastion's tokens
are [owned by the account](https://developers.cloudflare.com/fundamentals/api/get-started/account-owned-tokens/). A token
under a person's own profile can hold the permission
([Cloudflare](https://developers.cloudflare.com/fundamentals/api/how-to/create-via-api/), read 2027-01-02).

## Decision

1. **`live/cloudflare` applies with a token the owner makes for the session** under their own Cloudflare profile, on the
   bastion as on any other machine. It reaches NCode Group's account alone, and holds *Edit* on *Account API Tokens*,
   *Zone*, *Zone Settings* and *DNS*. This names the kind of token that ADR-1014 decision 5 asks for. The
   [runbook](../runbook.md)'s section 12 has the steps.
2. **The token expires the next day and works from the owner's IP addresses alone,** as
   [ADR-1009](1009-owner-applies-roots-with-short-lived-credentials.md) decision 4 says, and the owner deletes it right
   after the apply. The owner enters it at a hidden prompt, which keeps it in the shell's environment. When an agent runs
   the apply, the prompt writes it to a file in memory that only the owner's user can read, and the agent deletes that
   file after the apply. This amends ADR-1009 decision 4, which allows no file. The token never goes in a chat or on a
   disk.
3. **The plan uses a token that only reads,** so the owner reviews it before making the other: `ncode-bastion-read` on the
   bastion, and one made for the session on any other machine.
4. **The bastion's two tokens** keep the permissions ADR-1014 decision 4 gives them, and never make a zone or a token.

## Options considered

- **Lend the change token the permissions.** Cloudflare refuses one of them. Rejected.
- **Make the pipeline's tokens by hand.** The change token could then make the zones, but the pipeline's permissions would
  live outside the code, and the owner would handle two more secrets. Rejected.
- **Chosen:** one token for the session.

## Consequences

- The owner makes and enters one token for the first apply, and again about once a year to renew the pipeline's tokens.
- The token stops working by itself when its deletion is forgotten.
- It acts as the owner, so the account's audit log names the owner for what it does.

## References

- [Runbook](../runbook.md): section 12's steps.
- Cloudflare: [Account API tokens](https://developers.cloudflare.com/fundamentals/api/get-started/account-owned-tokens/).
