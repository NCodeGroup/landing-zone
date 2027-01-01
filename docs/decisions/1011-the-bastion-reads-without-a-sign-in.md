# 1011. The owner's bastion reads every AWS account without a sign-in, and changes workload accounts only within guardrails

- **Status:** Accepted (amended by 1014 and 1016)
- **Date:** 2027-01-01
- **Deciders:** NCode Group
- **Amends:** 1006 and 1009

## Context

[ADR-1009](1009-owner-applies-roots-with-short-lived-credentials.md) has the owner apply the landing zone's roots by
hand, signed in through IAM Identity Center, and keeps every credential short-lived, in the shell that applies. An
investigation or a firefight in a workload account needs access too, often from the owner's bastion, one machine that
runs unattended tools, where a browser sign-in with a passkey every hour is what stands in the way. Workloads deploy
from each product's GitHub Actions, through OIDC roles of their own, so the bastion needs no access to deploy.
[ADR-1005](1005-vendor-sign-in-and-second-owners.md) decision 2 keeps IAM users and access keys out of every account,
and [ADR-1006](1006-aws-accounts-and-service-control-policies.md) decision 5 keeps every IAM Roles Anywhere trust
anchor in the administrators' hands. IAM Roles Anywhere hands out a role's temporary credentials to a client that
signs with an X.509 certificate its trust anchor's certificate authority issued, and checks the revocation list
imported for that trust anchor ([IAM Roles Anywhere](https://docs.aws.amazon.com/rolesanywhere/latest/userguide/introduction.html),
read 2027-01-01). A service control policy bounds every member account and never the management account, and
CloudFormation StackSets deploy to every account of an organizational unit, and to each account that joins it, but
never to the management account
([StackSets](https://docs.aws.amazon.com/AWSCloudFormation/latest/UserGuide/stacksets-orgs-manage-auto-deployment.html),
read 2027-01-01).

## Decision

1. **The identity:** the bastion, and no other machine or pipeline, acts in NCode Group's AWS accounts without a
   sign-in: through IAM Roles Anywhere in `ncode-mgmt`, with a trust anchor, a profile and two roles,
   `ncode-bastion-read` and `ncode-bastion-change`, that only the client certificate with the one subject the root
   reads from the environment can assume, for one-hour sessions. No IAM user and no access key. The certificate
   authority's certificate and the subject stay out of the code and its text.
2. **Read-only access is settled and permanent:** the read-only role holds AWS's `ReadOnlyAccess` in `ncode-mgmt` and,
   through a role of the same name trusted by that role alone, in every member account, `ncode-audit` included, so an
   investigation can read the organization trail's logs. It is what the bastion uses by default.
3. **Changing infrastructure is a separate access:** the change role reaches a role of the same name, trusted by that
   role alone, in each workload account, every member account but `ncode-audit`, and holds no permission in
   `ncode-mgmt` but to assume those roles. A later decision can take it away and leave the read-only access as it is.
   Workloads deploy from GitHub Actions. A deployment or another change from the bastion is a justified exception
   only when the pipeline can't make it in time, such as a repair while GitHub Actions can't run, and the code that
   describes the change is brought in line through its own pull request after one.
4. **Secret and sensitive values** are denied to both roles, and to every role the change role creates: the values
   in Secrets Manager and in SSM's parameters, decrypting with any KMS key but the organization trail's, and the
   contents of S3 objects but the trail's logs. An explicit deny does it, the service control policy `ncode-bastion`
   in every member account, which adds to those of [ADR-1006](1006-aws-accounts-and-service-control-policies.md)
   decision 5, and the roles' own policies in `ncode-mgmt`, since AWS's read-only policy allows some of these reads.
   Names, settings, policies and metadata stay readable. The administrators, signed in through IAM Identity Center,
   and the workloads and pipelines that need a value keep reading it.
5. **The guardrails** are the permissions boundary `ncode-bastion-boundary`, which the change role of each workload
   account carries and every role it creates must carry, under the path `/ncode-bastion/`. It denies changes to the
   organization, its accounts and policies, IAM Identity Center, billing and budgets; IAM Roles Anywhere, the bastion's
   roles, their stacks and the boundary; IAM users, access keys and identity providers; creating a role without the
   boundary or removing it; assuming, passing or changing any role outside `/ncode-bastion/`,
   `OrganizationAccountAccessRole` and the administrators' roles among them; changing or deleting a managed policy
   outside that path, which such a role can hold; changing a secret's, a key's or a bucket's own policy or grants; and
   the landing zone's state and its key, and the organization trail and its bucket and key. Two ways are left and
   accepted. The change role can change a running workload, such as its code, which runs with the workload's own role
   and can then read a value the bastion can't. It can also create a role under `/ncode-bastion/`
   whose trust policy names a principal outside the account, such as an OIDC provider already there or another AWS
   account, which then holds what the boundary leaves until the role is deleted, whatever happens to the client
   certificate: no condition key tells what a trust policy names. Firefighting needs both, and the trail records
   each change.
6. **Revocation:** the trust anchor checks the certificate authority's revocation list, so revoking the client
   certificate ends its access here too. The role `ncode-bastion-crl-publisher`, which only the administrators
   assume, may import and update that list and do nothing else, and `ncode-bastion` denies both actions to every other
   principal of a member account but the administrators. No condition key ties an import to one trust anchor:
   `rolesanywhere:ImportCrl` has no resource type, and its only condition keys are the tags of the list it creates,
   which the caller chooses
   ([Roles Anywhere's actions](https://docs.aws.amazon.com/service-authorization/latest/reference/list_rolesanywhere.html),
   read 2027-01-01), so the role may import a list for any trust anchor of `ncode-mgmt`, which holds the bastion's
   alone. Disabling the trust anchor cuts the bastion off at once; no apply turns it back on.
7. **The landing zone's own roots** stay the owner's to apply, signed in through IAM Identity Center, as ADR-1009
   says. ADR-1009's consequence that no long-lived credential exists outside the vendors holds for every identity but
   the bastion's certificate, whose private key stays on the bastion and whose sessions last an hour.

## Options considered

- **The administrators' IAM Identity Center sign-in on the bastion.** No further identity, but each session needs a
  browser and a passkey, which an unattended tool can't give, and it grants every permission. Rejected.
- **An IAM user with an access key.** Simple, but it is the long-lived key ADR-1005 and ADR-1006 keep out. Rejected.
- **One role that reads and changes.** Fewer roles, but the change access couldn't be taken away alone, and every
  investigation would run with it. Rejected.
- **Service control policies alone as the guardrails.** They bound member accounts by the principal's name, but a role
  the change role creates needs a bound that travels with it. Chosen with the boundary, which does.
- **Chosen:** IAM Roles Anywhere with a read-only and a change role, deployed to member accounts by StackSets, with an
  explicit deny of secret values and a permissions boundary for the change role.

## Consequences

- The bastion investigates in every account with one-hour credentials and no sign-in, and reads the trail's logs.
- A value in Secrets Manager, SSM or an S3 object stays out of the bastion's reach, whoever compromises it; a value
  kept elsewhere, such as in a Lambda function's environment, a database or a log, is readable, so secrets live in
  Secrets Manager or SSM's encrypted parameters.
- The change role can't assume, pass or widen a role that reads secrets, and can't remove its own guardrails.
- Each account that joins the organization gets the read-only role, and the change role unless it is `ncode-audit`,
  without a change to the code.
- The certificate's renewal, revocation and the cut-off are numbered steps in the runbook.

## References

- [#25](https://github.com/NCodeGroup/landing-zone/issues/25).
- [main.tf](../../live/bootstrap/main.tf): the bastion's identity, roles, guardrails and service control policy.
- AWS: [IAM Roles Anywhere](https://docs.aws.amazon.com/rolesanywhere/latest/userguide/introduction.html).
