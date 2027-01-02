# 1023. The mail pipeline uploads the sign-in page's images with curl

- **Status:** Accepted
- **Date:** 2027-01-02
- **Deciders:** NCode Group

## Context

[ADR-1019](1019-the-mail-pipeline-changes-dns-and-branding-never-a-domain-or-a-mailbox.md) has the mail pipeline apply the
branding of the Microsoft tenant's sign-in page. Microsoft Graph takes each of its images as the body of a
[`PUT` request](https://learn.microsoft.com/en-us/graph/api/organizationalbranding-update), not as JSON. No provider does
that well (read and tested 2027-01-02):

- Microsoft's `microsoft/msgraph` and the generic REST providers send JSON alone, and `hashicorp/azuread` has no resource
  for the branding.
- `hashicorp/http` has only a data source, which would send the image while OpenTofu plans, before anyone has approved it.
- `devops-rob/terracurl` uploads a file, but one person publishes it, without a signature, and when it checks for changes
  it replaces every image on each plan.

## Decision

1. **`live/mail` keeps the branding in `terraform_data` resources,** one for the background color and one for each image.
   Each holds the color or the image's SHA-256, and sends it with `curl` when that changes.
2. **Only the apply sends anything,** so the owner approves each change first. Its token comes from the apply job's own
   Microsoft app, reaches `curl` through its standard input, and is in no plan, state or log.
3. **The images come from a release of [`NCodeGroup/brand`](https://github.com/NCodeGroup/brand),** unaltered.
   `live/mail/branding/brand.lock.json` pins the release and each file's SHA-256, and `validate` checks the files against
   it.

## Options considered

- **Upload by hand in the Microsoft Entra admin center.** Nothing in the repository would say what the page shows.
  Rejected.
- **TerraCurl.** It would run with the pipeline's credentials, and its plans never settle. Rejected.
- **Chosen:** `terraform_data` and `curl`, which add no provider.

## Consequences

- A plan shows that an image changes, by its SHA-256, and not what it looks like: the pull request shows that.
- OpenTofu doesn't read the branding back, so no plan shows a change made by hand in the admin center.
- Taking an image out of `live/mail` leaves it on the sign-in page until someone removes it in the admin center.
- An upload that fails makes the apply fail, and the next plan sends that image again.

## References

- [#14](https://github.com/NCodeGroup/landing-zone/issues/14).
- [live/mail](../../live/mail/README.md) and the [runbook](../runbook.md)'s section 13.
