# 1014. The owner's bastion reads NCode Group's Cloudflare account with one token, and changes its zones with another

- **Status:** Accepted (amended by 1020 and 1021)
- **Date:** 2027-01-01
- **Deciders:** NCode Group
- **Amends:** 1009 and 1011

## Context

[ADR-1011](1011-the-bastion-reads-without-a-sign-in.md) gives the owner's bastion read-only access to every AWS account
without a sign-in, and a separate access for a justified change, while workloads deploy from GitHub Actions. NCode
Group's Cloudflare account needs the same for an investigation, a manual operation or a repair.
[ADR-1009](1009-owner-applies-roots-with-short-lived-credentials.md) decision 4 allows only a Cloudflare token made for
the session, and none in a file. Cloudflare has no counterpart to IAM Roles Anywhere: its API takes a token, which
lasts until its expiry date or until it is deleted. An account-owned token belongs to one account rather than to a
person's login, and holds the permissions it was made with
([Cloudflare](https://developers.cloudflare.com/fundamentals/api/get-started/account-owned-tokens/), read 2027-01-01).
A permission to read settings can also show a secret: with *Account Settings Read*, the API returns the secret of a
Turnstile widget (tested 2027-01-01).

## Decision

1. **Two account-owned tokens** on NCode Group's Cloudflare account, kept on the bastion and on no other machine or
   pipeline, each in a file outside every clone that only its user can read. This amends ADR-1009 decision 4 and
   extends ADR-1011 from AWS to Cloudflare. Both reach that account alone and expire after a year.
2. **`ncode-bastion-read`** reads zones, DNS records, rules and account settings. It is what the bastion uses by
   default.
3. **`ncode-bastion-change`** also changes what a zone serves: its DNS records, settings, certificates, redirects, cache,
   Email Routing rules and firewall rules. Nothing on the bastion loads it by itself. A change with it is a justified
   exception, as ADR-1011 decision 3 says, and the code that describes the change is brought in line afterwards.
4. **Neither token** creates or changes an API token, a member, a zone, billing or an account setting, or runs code on
   Workers, and neither reads a secret value or the contents of a store: each leaves out *Account Settings Read* and
   every permission that reads stored data, and holds the metadata permission where Cloudflare offers one.
5. **Pipelines and roots** hold neither token. A product's pipeline uses the tokens its own repository makes, limited to
   its own zones ([ADR-1008](1008-split-with-identity-platform.md) decision 2), and the owner applies a landing zone root
   for Cloudflare with a token made for the session, as ADR-1009 says.
6. **Revocation:** the owner deletes a token on Cloudflare's website. Neither token can delete itself or the other.

## Options considered

- **A token for each session.** Nothing at rest, but the bastion's unattended tools can't read anything without the
  owner. Rejected for the bastion, and kept for the landing zone's roots.
- **One token with every permission.** Simpler, but every tool on the bastion would hold the means to change members and
  make further tokens. Rejected.
- **One token that reads and changes.** One file, but each read would carry the power to change DNS. Rejected.
- **Chosen:** a read-only token by default, and a second, bounded one that is loaded on purpose.

## Consequences

- The bastion inspects Cloudflare at any time, and repairs a zone without a sign-in.
- Both tokens work from any address, as the Porkbun key of
  [ADR-1013](1013-the-registrar-root-applies-with-a-porkbun-api-key.md) does. Someone who takes the change token can
  send a zone's web traffic and mail elsewhere until the owner deletes it, so the owner deletes it at once when it may
  have been taken.
- The account's member list isn't readable from the bastion, since *Account Settings Read* covers it too.

## References

- [Runbook](../runbook.md): section 3's steps for the bastion's tokens.
- Cloudflare: [Account-owned tokens](https://developers.cloudflare.com/fundamentals/api/get-started/account-owned-tokens/)
  and [API token permissions](https://developers.cloudflare.com/fundamentals/api/reference/permissions/).
