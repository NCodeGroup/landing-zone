# 1022. The Microsoft tenant's owner signs in with the address people write to, and the emergency administrator doesn't

- **Status:** Accepted
- **Date:** 2027-01-02
- **Deciders:** NCode Group
- **Amends:** 1017

## Context

[ADR-1017](1017-no-account-depends-on-what-it-hosts-for-access.md) decision 3 never lets the administrator of a mail or
directory tenant sign in with a name at a domain the tenant hosts. Its decision 4 lets a convenience use such a loop, as
long as the last way in doesn't. Microsoft 365 ties an account's sign-in name to its primary email address: making an
address at `ncodegroup.com` the primary one in the admin center also makes it the sign-in name (seen 2027-01-02). Keeping
two names takes a further step in another admin center, and gives the owner one name to sign in with and another to write
from.

## Decision

1. **The owner signs in to the Microsoft tenant with their address at `ncodegroup.com`,** which is also their primary
   email address. This amends ADR-1017 decision 3 for that account alone.
2. **The emergency administrator keeps its name at `ncodegroup.onmicrosoft.com`,** which no domain of NCode Group's can
   take down. It is the last way in that ADR-1017 decision 4 asks for, and `live/entra` refuses any other name for it.
3. **The owner's name at `ncodegroup.onmicrosoft.com` stays as an alias,** so mail to it still arrives.

## Options considered

- **Two names for the owner.** The tenant's own name to sign in with, and the address at `ncodegroup.com` to write from.
  It keeps to ADR-1017 as written, and protects nothing that the emergency administrator doesn't. Rejected.
- **A third account for administration.** The owner's everyday account would hold no administrator role. It suits a second
  maintainer, and is one more sign-in to protect for one person. Not chosen for now.
- **Chosen:** one name for the owner, and an emergency administrator that depends on no domain.

## Consequences

- People see one address of the owner's, for mail and for shared files.
- When `ncodegroup.com` is lost or removed from the tenant, the owner's sign-in name changes or fails, and the emergency
  administrator repairs it. Its yearly test, in ADR-1017 decision 6, matters more.
- A password and a passkey belong to the account and not to its name, so a fault in the domain's DNS or mail doesn't stop
  the owner's sign-in.

## References

- [Runbook](../runbook.md): section 10's steps.
