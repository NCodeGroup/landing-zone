# Architecture Decision Records

How landing-zone records its decisions: one short Markdown file per decision, kept in this folder and changed in
the same pull request as the code it explains.

## When to Write One

Write a record for a non-obvious choice that someone would otherwise question again: a design with real alternatives,
a trade-off that looks wrong without its reasons, or a departure from the project template. The conventions themselves
go in `AGENTS.md` or the instruction files it lists; a record explains why a convention is what it is.
`/analyze-decision` compares the options and writes one, in a worktree of its own, where it lands with the plan that
builds it. Work bigger than one plan starts as a design document in `docs/designs/`, from
[its template](../designs/_template.md), and each of its decisions becomes a record here when its phase lands.

## How to Write One

- Copy [0000-template.md](0000-template.md) to `NNNN-kebab-case-title.md`, starting from `1000`. Numbers below 1000
  are the project template's, in [project-template/](project-template/README.md), so an ADR number names one record
  across both folders. `.template/Test-AdrIndex.ps1` fails a new record numbered below 1000; records the project
  already had keep their numbers.
- Take a number no one else holds. Fetch first, then take the next number above both the highest record numbered 1000
  or more on `origin/<default branch>` and any record an open branch, pull request or worktree is writing. Check again
  after rebasing or merging the default branch, and when the number was taken meanwhile, renumber the file, its title,
  its index row and every link to it. Two records never share a number; `.template/Test-AdrIndex.ps1` fails when they
  do.
- Add the record to the index below, in the same change.

## Statuses

- `Proposed`: the decision is open.
- `Accepted`: the decision holds.
- `Deprecated`: the decision no longer applies, and nothing replaces it.
- `Superseded by NNNN`: a later record replaces it whole.

Never rewrite the decision of an accepted record; fixing a typo or a broken link is fine. A changed decision is a new
record, and the old record's status and index row say so. When the new record changes only part of the old one, the old
one stays `Accepted` with a note, "Accepted (amended by NNNN)", and the new one's index row says "(amends NNNN)". A
record amended again keeps each number in its note, in ascending order, such as "Accepted (amended by 0012 and 0015)",
and an index row whose record both amends one and is amended holds both notes, the amends first. The old record's text
is not edited beyond its status line. A record that one record replaces while another changes the rules it held, in the
same change, names both on its status line and index row, "Superseded by NNNN and MMMM", and drops its "(amended by
NNNN)" note: an earlier amendment stays recorded in the amending record's `Amends:` line and its index row.

## What a Record Is

A record is a decision the project made, not an authority. Where an external standard or current security practice
governs, it wins: a record that conflicts with one is superseded to align with it, never cited to justify the
deviation.

## Writing Rules

- Write every section in the present tense, so it reads the same a year later: what is, and why. Avoid words that
  date it, such as "now", "new", "currently", "previously", "originally", "we decided to change" or "the first
  version"; the history belongs in the commit log and in the records a record supersedes.
- Give a volatile fact (a price, a quota, a limit, a supported version) its source and the date it was read, and mark
  an estimate as an estimate.
- Name a pinned tool, package, action or template version by the file that pins it, such as a workflow or
  `.copier-answers.yml`, never by its version number, so a routine pin bump leaves the record true.
- Keep a record short, and link to the code, issues and records it depends on rather than restating them.

## The Template's Decisions

The project template's own decisions are in [project-template/](project-template/README.md). Template updates replace
that folder. To decide otherwise, write a record here that says "Supersedes: project-template ADR-NNNN" and list the
override in `AGENTS.md`.

## Index

One row per record of landing-zone's own, numbered from 1000; an empty table means it has none. The template's
records are indexed in [project-template/](project-template/README.md).

| ADR | Decision | Status |
| --- | --- | --- |
| [1000](./1000-the-landing-zone-covers-every-vendor.md) | The landing zone is NCode Group's account layer at every vendor, as code where the vendor's API allows | Accepted |
| [1001](./1001-the-landing-zone-is-public.md) | The landing zone's code, decisions and issues live in the public NCodeGroup/landing-zone repository | Accepted (amended by 1016) |
| [1002](./1002-an-aws-organization-of-its-own.md) | NCode Group has an AWS organization of its own, whose management account runs no workload | Accepted (amended by 1015) |
| [1003](./1003-owner-logins-use-recovery-sub-addresses.md) | Each owner account signs in with a unique sub-address of the owner's recovery mailbox | Accepted |
| [1004](./1004-vendor-accounts-are-ncode-groups-own.md) | NCode Group's vendor accounts are its own, never shared with its operator's personal use | Accepted |
| [1005](./1005-vendor-sign-in-and-second-owners.md) | People sign in to each vendor with its own login and a passkey, and a second owner gets a login of their own | Accepted (amended by 1017) |
| [1006](./1006-aws-accounts-and-service-control-policies.md) | NCode Group's AWS organization has a management, an audit and a platform account, bounded by service control policies | Accepted (amended by 1010, 1011 and 1015) |
| [1007](./1007-budget-alerts-at-every-billing-vendor.md) | Every vendor that can bill NCode Group has a budget alert, sent to the owner's recovery mailbox | Accepted |
| [1008](./1008-split-with-identity-platform.md) | The landing zone takes the organization-level resources of identity-platform's bootstrap, and the platform keeps its own | Accepted (amended by 1013) |
| [1009](./1009-owner-applies-roots-with-short-lived-credentials.md) | The owner applies the landing zone's roots by hand with short-lived credentials, and their state is encrypted | Accepted (amended by 1011, 1013, 1014, 1016, 1018 and 1021) |
| [1010](./1010-trail-bucket-policy-exempts-the-apply-role.md) | The trail bucket's service control policy exempts the role the landing zone applies through | Accepted (amends 1006; amended by 1012) |
| [1011](./1011-the-bastion-reads-without-a-sign-in.md) | The owner's bastion reads every AWS account without a sign-in, and changes workload accounts only within guardrails | Accepted (amends 1006 and 1009; amended by 1014 and 1016) |
| [1012](./1012-administrators-sign-in-to-every-account.md) | The administrators sign in to every AWS account through IAM Identity Center, while OpenTofu reaches `ncode-audit` through `OrganizationAccountAccessRole` | Accepted (amends 1010) |
| [1013](./1013-the-registrar-root-applies-with-a-porkbun-api-key.md) | The owner applies the registrar root with a Porkbun API key limited to the domains permission | Accepted (amends 1008 and 1009) |
| [1014](./1014-the-bastion-reads-cloudflare-with-one-token-and-changes-it-with-another.md) | The owner's bastion reads NCode Group's Cloudflare account with one token, and changes its zones with another | Accepted (amends 1009 and 1011; amended by 1020 and 1021) |
| [1015](./1015-the-platform-gets-a-new-aws-account.md) | The platform gets a new AWS account that the landing zone creates, and its old account is closed | Accepted (amends 1002 and 1006) |
| [1016](./1016-bootstrap-is-applied-by-hand-and-everything-else-by-a-pipeline.md) | Bootstrap is applied by hand, and everything after it by GitHub Actions | Accepted (amends 1001, 1009 and 1011) |
| [1017](./1017-no-account-depends-on-what-it-hosts-for-access.md) | No account depends on what it hosts or controls for access, recovery or repair | Accepted (amends 1005; amended by 1022) |
| [1018](./1018-the-microsoft-tenants-access-is-a-bootstrap-root.md) | The Microsoft tenant's access is a bootstrap root, applied with an app that lasts one session | Accepted (amends 1009; amended by 1019) |
| [1019](./1019-the-mail-pipeline-changes-dns-and-branding-never-a-domain-or-a-mailbox.md) | The mail pipeline changes DNS and branding, never a domain or a mailbox | Accepted (amends 1018) |
| [1020](./1020-the-bastions-change-token-gets-two-more-permissions-for-one-apply.md) | The bastion's change token gets two more permissions for one apply of the Cloudflare root | Superseded by 1021 (amends 1014) |
| [1021](./1021-the-cloudflare-root-applies-with-a-token-made-for-the-session.md) | The Cloudflare root applies with a token the owner makes for the session under their own profile | Accepted (supersedes 1020; amends 1009 and 1014) |
| [1022](./1022-the-tenants-owner-signs-in-with-the-address-people-write-to.md) | The Microsoft tenant's owner signs in with the address people write to, and the emergency administrator doesn't | Accepted (amends 1017) |
| [1023](./1023-the-mail-pipeline-uploads-the-sign-in-pages-images-with-curl.md) | The mail pipeline uploads the sign-in page's images with curl | Accepted |
