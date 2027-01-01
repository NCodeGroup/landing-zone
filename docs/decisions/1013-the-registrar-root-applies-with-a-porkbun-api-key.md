# 1013. The owner applies the registrar root with a Porkbun API key limited to the domains permission

- **Status:** Accepted
- **Date:** 2027-01-01
- **Deciders:** NCode Group
- **Amends:** 1008 and 1009

## Context

Porkbun, the registrar of NCode Group's domains, has an API that reads and sets a domain's nameservers, DS records,
glue records, contacts and auto-renew
([Porkbun API](https://porkbun.com/api/json/v3/documentation), version 3.163, read 2027-01-01).
[ADR-1008](1008-split-with-identity-platform.md) decision 1 leaves the registrar account's settings to the runbook, and
[ADR-1009](1009-owner-applies-roots-with-short-lived-credentials.md) decision 4 allows no long-lived key and none
written to a file. Porkbun has no short-lived sign-in for its API: an API key lasts until the account holder deletes
it. Each key can be limited to source IP addresses, to domains and to permissions: `read`, which every key has; `dns`;
`domains`, which covers nameservers, contacts, auto-renew, glue records, DNSSEC, transfer settings, the move of a
domain to Cloudflare and the download of the certificates Porkbun issues; `email`; `hosting`; `purchase`, anything that
charges; `funding`; and `account`. Turning auto-renew on needs `purchase`, and turning it off needs only `domains`.
Each domain also has an API access setting of its own, which has to be on for any key to reach it. The API has no call
that unlocks a domain or hands out its auth code for a transfer away: its transfer calls bring a domain in from another
registrar, and a push into another Porkbun account is made on the website
([Porkbun API reference](https://porkbun.com/llms-full.txt), read 2027-01-01).

## Decision

1. **The registrar root:** `live/registrar` sets the nameservers and the DS records of NCode Group's domains through
   Porkbun's API, and the owner applies it by hand as ADR-1009 decision 1 says. This amends ADR-1008 decision 1, which
   leaves the whole registrar account to the runbook: auto-renew, the contacts, the registrar lock, WHOIS privacy and
   each domain's API access stay runbook steps on the website.
2. **The key:** the root applies with a Porkbun API key, the one long-lived key the landing zone holds. This amends
   ADR-1009 decision 4, which allows none and none in a file. The key belongs to NCode Group's account and has the
   permission `domains` alone besides `read`. It never has `purchase`, `funding` or `account`. The owner decided on
   2027-01-01 not to limit it to domains or to source IP addresses, and accepts what that leaves open: the key works
   from any address, and on every domain the account holds whose API access is on, not only on the domains of the
   root's list.
3. **Where it lives:** the owner's bastion ([ADR-1011](1011-the-bastion-reads-without-a-sign-in.md)) may keep it in a
   file outside every clone that only its user can read. From any other machine, and from the personal account before
   the domains move into NCode Group's, the owner makes a key for one apply, with the same permissions, enters it by
   hand in the shell that applies, and deletes it at Porkbun afterwards; a key made in the personal account also
   reaches that account's other domains whose API access is on, until it is deleted. No workflow holds a Porkbun key.
4. **What someone who takes the key can do:** from any address, and on every domain of the account whose API access
   is on, replace a domain's nameservers, which sends its DNS and mail elsewhere; add or delete its DS records, which
   breaks or removes its DNSSEC; change its contacts and glue records; turn its auto-renew off, so it would lapse at
   its expiry; change its transfer settings; move it to a Cloudflare account; and download the certificates Porkbun
   issued for it. It can't buy, renew or charge anything, add credit, change the account, unlock a domain or start a
   transfer away.
5. **Revocation:** the owner deletes the key under *API Access* on Porkbun's website, or revokes it with its own
   credentials through the API's `apikey/revoke` call, then compares each domain with the root's code and reads every
   domain's contacts, auto-renew and transfer settings. The runbook's registrar section numbers these steps, and the
   replacement of the key each year.

## Options considered

- **The registrar stays in the runbook.** No key exists, but every change of a nameserver or a DS record, such as a
  zone's move to another DNS host, is made by hand on the website, unreviewed. Rejected.
- **A key with every permission, or Porkbun's "Manage, but no purchases".** Simpler to make, but it adds DNS records,
  mail, hosting and the account to what a taken key reaches. Rejected.
- **A key also limited to NCode Group's domains and to the bastion's public IP address.** A taken key would reach only
  those domains, and only from the bastion's address. The owner decided against both limits on 2027-01-01. Rejected.
- **A key for one apply everywhere, never kept.** No key at rest, but the bastion, which runs the landing zone's
  unattended tools, needs a new key for each apply. Chosen for every machine but the bastion.
- **Chosen:** one key with the `domains` permission alone besides `read`, limited to no domain and no address, kept
  only on the bastion.

## Consequences

- Each change of a domain's nameservers or DS records is a pull request that the owner applies.
- A taken key reaches, from any address, every domain of the account whose API access is on, until the owner revokes
  it, so the owner revokes it at once when it may have been taken.
- Auto-renew, the contacts, the registrar lock and WHOIS privacy stay manual, and each domain's API access is on.

## References

- [#34](https://github.com/NCodeGroup/landing-zone/issues/34).
- [main.tf](../../live/registrar/main.tf): the domains, their nameservers and their DS records.
- [Runbook](../runbook.md): the registrar section's key, applies, replacement and revocation.
- Porkbun: [API documentation](https://porkbun.com/api/json/v3/documentation).
