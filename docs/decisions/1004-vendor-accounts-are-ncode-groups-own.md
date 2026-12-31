# 1004. NCode Group's vendor accounts are its own, never shared with its operator's personal use

- **Status:** Accepted
- **Date:** 2026-12-31
- **Deciders:** NCode Group

## Context

Some of NCode Group's vendor accounts can be shared with its operator's personal use, such as the registrar's, the DNS
provider's, and the mail tenant that serves NCode Group's company domain. A shared account mixes what NCode Group owns
with what it doesn't: a second owner of NCode Group would see, or be kept from, the operator's personal domains and
mail, and a bill or an audit trail can't say whose resource it was.
[ADR-1002](1002-an-aws-organization-of-its-own.md) gives NCode Group an AWS organization of its own for the same
reasons.

The vendors move resources between accounts at no charge (read 2026-12-31):

- [Porkbun](https://kb.porkbun.com/article/72-how-to-push-a-domain-into-another-account), the registrar, pushes a domain into another Porkbun account for free; the receiving account accepts it
  within 72 hours.
- [Cloudflare](https://developers.cloudflare.com/fundamentals/manage-domains/move-domain/) moves a domain to another account by adding the domain there and pointing the registrar's nameservers at
  the receiving account's. DNSSEC is removed first and set up again afterwards, the DNS records are exported
  and imported, and the zone in the old account is marked Moved Away.
- A mail tenant releases a domain, and another tenant verifies it; mail to the domain is interrupted while it moves.

The Azure subscription NCode Group could use comes with a Visual Studio subscription. Its
[monthly Azure credit](https://azure.microsoft.com/en-us/pricing/member-offers/credit-for-visual-studio-subscribers/) is for
an individual's development and testing only: Microsoft may suspend a resource it finds in production use, and
production needs a paid subscription, such as pay-as-you-go. A Visual Studio subscription provided through an employer
belongs to that employer.

## Decision

1. Every vendor account the landing zone covers is NCode Group's own, wherever the vendor moves domains, zones or
   resources between accounts at no cost, as the registrar, Cloudflare and the mail provider do.
2. The shared registrar, DNS and mail accounts each get an NCode Group account of their own, and NCode Group's domains,
   zones and mail move into them. The operator's personal resources stay where they are.
3. The Visual Studio subscription's Azure credit isn't NCode Group's to use for the landing zone, whoever's it turns
   out to be: its terms allow only an individual's development and testing. NCode Group's Azure use gets a
   pay-as-you-go subscription of its own, created when a product first needs Azure.
4. Each move is a story of its own, with numbered steps in the runbook, scheduled so a domain's mail or DNS is
   interrupted for as short a time as the vendor allows.

## Options considered

- **Keep the shared accounts.** No moves, but NCode Group's resources stay mixed with personal ones, and no second
  owner can be given the account. Rejected.
- **Use the Visual Studio subscription for clusters.** Its credit costs nothing, but its terms forbid production use,
  and it may not be NCode Group's. Rejected.
- **Chosen:** accounts of NCode Group's own at every vendor, with the shared resources moved into them.

## Consequences

- Each account's owner, bill and audit trail are NCode Group's alone, and a second owner can be added to it.
- The moves take planned work: the Cloudflare move resets DNSSEC and the zone's certificates, and the mail move
  interrupts mail to the domain for a while.

## References

- [#2](https://github.com/NCodeGroup/landing-zone/issues/2) decision 4.
- Porkbun: [How to push a domain into another account](https://kb.porkbun.com/article/72-how-to-push-a-domain-into-another-account).
- Cloudflare: [Move a domain between Cloudflare accounts](https://developers.cloudflare.com/fundamentals/manage-domains/move-domain/).
- Microsoft: [Monthly Azure credit for Visual Studio subscribers](https://azure.microsoft.com/en-us/pricing/member-offers/credit-for-visual-studio-subscribers/).
