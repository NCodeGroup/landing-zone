# Runbook

The landing zone's numbered manual steps: what no vendor's API does, such as signing up, proving identity, moving a
domain or adding a second owner, and the applies of the roots under `live/`, which the owner runs by hand
([ADR-1000](decisions/1000-the-landing-zone-covers-every-vendor.md),
[ADR-1009](decisions/1009-owner-applies-roots-with-short-lived-credentials.md)).

Each step names who does it and how to check it:

- **The owner** is the person who owns NCode Group's vendor accounts. Every sign-up, sign-in, apply and move is the
  owner's.
- **The second owner** is a second maintainer, once one joins, with a login of their own at each vendor
  ([ADR-1005](decisions/1005-vendor-sign-in-and-second-owners.md)).
- **An agent** writes and changes these steps and the code they apply, in a pull request, and runs none of them.

A step changes in the same pull request as the code or the decision it follows.

## Before You Start

- Every account below gets a passkey or a hardware security key wherever the vendor offers one, and its backup or
  recovery codes are kept offline; an authenticator app's code is a backup only
  ([ADR-1005](decisions/1005-vendor-sign-in-and-second-owners.md)).
- Every owner login and every AWS root email is a sub-address of the owner's recovery mailbox, unique to its account
  and never at one of NCode Group's domains ([ADR-1003](decisions/1003-owner-logins-use-recovery-sub-addresses.md)).
  This page names them by placeholder; the owner's password manager holds the real addresses.
- Account IDs, root emails, IP addresses and contacts stay out of this repository, its issues and its pull requests
  ([ADR-1001](decisions/1001-the-landing-zone-is-public.md)).

| Placeholder | Meaning |
| --- | --- |
| `<mailbox>@<domain>` | The owner's recovery mailbox, off NCode Group's domains |
| `<mailbox>+<name>@<domain>` | Its sub-address for one account, such as `<mailbox>+ncode-audit@<domain>` |
| `<aws-region>` | The Region of the landing zone's state, `us-west-2` |
| `<state folder>` | A folder on the owner's machine outside every clone, for the first applies' local state |

## 1. AWS: the Bootstrap Root

[`live/bootstrap`](../live/bootstrap/README.md) adopts NCode Group's AWS organization and creates the `ncode-audit`
account and, in it, the bucket and the KMS key that hold the landing zone's state
([ADR-1002](decisions/1002-an-aws-organization-of-its-own.md),
[ADR-1006](decisions/1006-aws-accounts-and-service-control-policies.md)). Its first applies run on local state encrypted
with a passphrase; then its state moves into the bucket it created and is encrypted with the key it created
([ADR-1009](decisions/1009-owner-applies-roots-with-short-lived-credentials.md)).

### Before the First Apply

1. **The management account.** Sign up at AWS with "Sign up for AWS (advanced)", never the default "Sign up for AWS
   (new)" flow, with the root email `<mailbox>+ncode-mgmt@<domain>`, the account name `ncode-mgmt`, a payment method
   and the phone verification. Give the root user a passkey or a hardware security key as its MFA device.
   - Who: the owner.
   - Check: signed in as the root user, the console's account page names the account `ncode-mgmt`, and IAM's security
     credentials page lists an MFA device for the root user.
2. **The organization.** Signed in as the root user, open AWS Organizations and choose *Create an organization*, with
   all features. Copy the organization ID, `o-` and its letters and digits, into the password manager.
   - Who: the owner.
   - Check: AWS Organizations shows `ncode-mgmt` as the management account of the organization.
3. **IAM Identity Center,** which the owner signs in through for every apply. Switch the console to `<aws-region>`
   first, then enable IAM Identity Center as an organization instance. Under *Settings*, require MFA every time a user
   signs in, with security keys and built-in authenticators. Create the group `administrators`, a user for the owner
   with the email `<mailbox>+ncode-sso@<domain>` in that group, and the permission set `AdministratorAccess` from AWS's
   managed policy with a one-hour session, and assign the group with that permission set to `ncode-mgmt`. Accept the
   user's invitation, set its password and register a passkey or a hardware security key.
   - Who: the owner.
   - Check: the AWS access portal, signed in as the owner's user, lists `ncode-mgmt` with `AdministratorAccess`.
4. **The local profile.** Run `aws configure sso` with the access portal's URL and `<aws-region>`, choose `ncode-mgmt`
   and `AdministratorAccess`, and name the profile `ncode-mgmt-admin`. Then sign out of the root user and keep its
   credentials offline: it is the break-glass access, used only when IAM Identity Center fails.
   - Who: the owner.
   - Check: `aws sts get-caller-identity --profile ncode-mgmt-admin` prints the management account's ID and a role ARN
     with `AWSReservedSSO_AdministratorAccess_` in it.
5. **The state passphrase.** Generate at least 32 random characters and store them in the password manager before the
   first apply: until the state moves into the bucket, losing the passphrase loses the state.
   - Who: the owner.
   - Check: the password manager holds the passphrase.

### The First Applies, on Local State

6. **The shell.** Open a new PowerShell in the clone's `live/bootstrap` folder and give it the credentials and the
   values the root reads, for this shell only and never in a file:

   ```powershell
   $env:AWS_PROFILE = 'ncode-mgmt-admin'
   aws sso login
   $env:TF_VAR_management_account_id = Read-Host 'Management account ID'
   $env:TF_VAR_aws_region = Read-Host 'Region'
   $env:TF_VAR_audit_root_email = Read-Host 'Root email of ncode-audit'
   $env:TF_VAR_organization_id = Read-Host 'Organization ID'
   $env:TF_VAR_state_passphrase = Read-Host -MaskInput 'State passphrase'
   ```

   - Who: the owner.
   - Check: `aws sts get-caller-identity` prints the management account's ID.
7. **The override file.** Create `bootstrap_override.tf` in `live/bootstrap`, with the full path of `<state folder>` in
   place of the placeholder. It keeps the state on the owner's machine and makes the passphrase method primary until
   the state moves; `.gitignore` keeps every `*_override.tf` out of Git:

   ```hcl
   terraform {
     backend "local" {
       path = "<state folder>/bootstrap.tfstate"
     }

     encryption {
       state {
         method   = method.aes_gcm.passphrase
         enforced = true
       }

       plan {
         method   = method.aes_gcm.passphrase
         enforced = true
       }
     }
   }
   ```

   - Who: the owner.
   - Check: `git status --short --ignored` lists `!! bootstrap_override.tf`.
8. **The organization and the audit account.** The audit account's provider needs the account's ID, which exists only
   once the account does, so this apply targets the organization, the account and the management account's alias:

   ```powershell
   tofu init
   tofu plan -out bootstrap.tfplan -target aws_organizations_organization.this -target aws_organizations_account.audit -target aws_iam_account_alias.management
   tofu apply bootstrap.tfplan
   ```

   - Who: the owner.
   - Check: the plan imports the organization with no change and adds the account and the alias, and changes or
     destroys nothing; after the apply, AWS Organizations lists `ncode-audit` as active, and its welcome mail reaches
     `<mailbox>+ncode-audit@<domain>`.
9. **The rest of the root.** Plan and apply without a target:

   ```powershell
   tofu plan -out bootstrap.tfplan
   tofu apply bootstrap.tfplan
   ```

   - Who: the owner.
   - Check: the plan only adds, the audit account's alias, the key, its alias, the bucket and the bucket's settings;
     after the apply, `tofu output state_bucket` prints `ncode-audit-tofu-state-` and the audit account's ID.

### The Move of the State into the Bucket

10. **The move.** Give the shell the audit account's ID, delete the override file and let OpenTofu copy the state into
    the bucket, answering `yes` when it asks. The passphrase method, the encryption's fallback, reads the local state,
    and the audit account's KMS key encrypts the copy:

    ```powershell
    $env:TF_VAR_audit_account_id = tofu output -raw audit_account_id
    Remove-Item bootstrap_override.tf
    tofu init -migrate-state
    ```

    - Who: the owner.
    - Check: `tofu plan` reports no changes, and `tofu state list` lists the bucket, read from the bucket itself.
11. **Clean up.** Delete `<state folder>/bootstrap.tfstate`, its `.backup` file and `bootstrap.tfplan`, then close the
    shell and let the AWS session expire.
    - Who: the owner.
    - Check: `Test-Path` is `False` for each of the three files.

### Later Applies

12. **Each later apply,** once its pull request has merged: in a new shell in `live/bootstrap`, set `AWS_PROFILE`, run
    `aws sso login`, and set `TF_VAR_management_account_id`, `TF_VAR_aws_region`, `TF_VAR_audit_root_email` and
    `TF_VAR_audit_account_id`, as step 6 does; the passphrase and the organization ID aren't needed again. Then run
    `tofu init`, `tofu plan -out bootstrap.tfplan`, review the plan, `tofu apply bootstrap.tfplan`, and delete
    `bootstrap.tfplan`.
    - Who: the owner.
    - Check: a `tofu plan` after the apply reports no changes.

### Rollback

- A failed apply before the move leaves the local state as the last apply wrote it: correct the cause and run the same
  step again.
- A failed move leaves the local state in place: create the override file of step 7 again, run `tofu init
  -reconfigure`, check that `tofu plan` reports no changes, and try step 10 again.
- After the move, a bad apply is undone by restoring the state object's previous version: the bucket keeps each
  earlier version for 90 days.
