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
  This page names them by placeholder; the owner's password manager holds the real addresses. A filter in the recovery
  mailbox keeps mail to each of them out of spam, since a vendor's security notices and account recovery go there.
- Account IDs, root emails, IP addresses and contacts stay out of this repository, its issues and its pull requests
  ([ADR-1001](decisions/1001-the-landing-zone-is-public.md)).

| Placeholder | Meaning |
| --- | --- |
| `<mailbox>@<domain>` | The owner's recovery mailbox, off NCode Group's domains |
| `<mailbox>+<name>@<domain>` | Its sub-address for one account, such as `<mailbox>+ncode-audit@<domain>`. A vendor login's name is `ncode-<vendor>`, since the owner's mailbox can hold a personal login at the same vendor |
| `<aws-region>` | The Region of the landing zone's state, `us-west-2` |
| `<state folder>` | A folder on the owner's machine outside every clone, for the first applies' local state |

## 1. AWS: the Bootstrap Root

[`live/bootstrap`](../live/bootstrap/README.md) adopts NCode Group's AWS organization and creates the `ncode-audit`
account and, in it, the bucket and the KMS key that hold the landing zone's state, and adds the organization's trail,
service control policies and budget, the administrators' IAM Identity Center sign-in, which it adopts, and the
bastion's IAM Roles Anywhere identity and its roles in every member account
([ADR-1002](decisions/1002-an-aws-organization-of-its-own.md),
[ADR-1006](decisions/1006-aws-accounts-and-service-control-policies.md)). Its first applies run on local state encrypted
with a passphrase; then its state moves into the bucket it created and is encrypted with the key it created
([ADR-1009](decisions/1009-owner-applies-roots-with-short-lived-credentials.md)).

### Before the First Apply

1. **The management account.** Sign up at AWS with "Sign up for AWS (advanced)", never the default "Sign up for AWS
   (new)" flow, with the root email `<mailbox>+ncode-mgmt@<domain>`, the account name `ncode-mgmt`, a payment method
   and the phone verification. Give the root user a passkey or a hardware security key as its MFA device. Set no IAM
   account alias: step 8 creates it, and fails when it already exists.
   - Who: the owner.
   - Check: signed in as the root user, the console's account page names the account `ncode-mgmt`, and IAM's security
     credentials page lists an MFA device for the root user.
2. **The organization.** Signed in as the root user, open AWS Organizations and choose *Create an organization*, with
   all features. Copy the organization ID, `o-` and its letters and digits, into the password manager. Then open
   CloudFormation, *StackSets*, and choose *Activate trusted access with AWS Organizations*, which the bastion's roles
   in every member account need.
   - Who: the owner.
   - Check: AWS Organizations shows `ncode-mgmt` as the management account of the organization, and its *Services*
     page lists CloudFormation StackSets with trusted access enabled.
3. **IAM Identity Center,** which the owner signs in through for every apply. Still signed in as the root user of
   `ncode-mgmt`:
   1. Switch the console to `<aws-region>`, since the primary Region can't change later, then enable IAM Identity
      Center as an organization instance. Choose *Single-Region instance*: a multi-Region one needs a customer managed
      KMS key, at a charge, and a Region can be added later.
   2. Under *Settings*, require MFA every time a user signs in, with security keys and built-in authenticators only.
   3. Under *Groups*, create the group `administrators`.
   4. Under *Users*, add a user for the owner, the owner's own sign-in from here on in place of the root user. Its
      email is `<mailbox>+ncode-sso@<domain>`, a new sub-address of the recovery mailbox that needs no mailbox of its
      own. Choose its username with care, since it can't change later, have AWS email the password instructions, and
      add the user to `administrators`.
   5. Under *Permission sets*, create `AdministratorAccess` from AWS's managed policy of that name, with a one-hour
      session. Leave its description and relay state empty and add no tags: the root sets none of them, so step 9's
      plan would change a permission set that has one, which that step's check doesn't allow.
   6. Under *AWS accounts*, assign the group `administrators` to `ncode-mgmt` with that permission set, and to no
      other account: step 9's apply assigns it to each member account, and the root's code, never the console,
      makes and removes those assignments.
   7. Open the invitation in the recovery mailbox, set the user's password and register a passkey or a hardware
      security key. Store the username, the email and the access portal's URL in the password manager.
   - Who: the owner.
   - Check: the AWS access portal, signed in as the owner's user, lists `ncode-mgmt` with `AdministratorAccess`.
4. **The local profile.** Run `aws configure sso` and answer its prompts:

   | Prompt | Answer |
   | --- | --- |
   | SSO session name | `ncode`, never the name of a session that signs in to another portal |
   | SSO start URL | The access portal's URL, from the password manager |
   | SSO region | `<aws-region>` |
   | SSO registration scopes | Enter, for the default `sso:account:access` |
   | The browser's sign-in | The owner's user of step 3, then allow the access |
   | Account and role, asked only when there are several | `ncode-mgmt` and `AdministratorAccess` |
   | Default client Region | `<aws-region>` |
   | CLI default output format | `json` |
   | Profile name | `ncode-mgmt-admin` |

   When the browser runs on another machine than the shell, run `aws configure sso --use-device-code` instead. Then
   sign out of the root user and keep its credentials offline: it is the break-glass access, used only when IAM
   Identity Center fails.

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
   $env:TF_VAR_budget_alert_email = Read-Host 'Budget alert email'
   $env:TF_VAR_bastion_ca_certificate = Get-Content -Raw (Read-Host 'Path of the bastion CA certificate')
   $env:TF_VAR_bastion_certificate_cn = Read-Host 'Common name of the bastion certificate'
   $env:TF_VAR_state_passphrase = Read-Host -MaskInput 'State passphrase'
   ```

   Answer the `Read-Host` prompts:

   | Prompt | Answer |
   | --- | --- |
   | Management account ID | The 12 digits of `ncode-mgmt`'s account ID, without dashes |
   | Region | `<aws-region>` |
   | Root email of ncode-audit | `<mailbox>+ncode-audit@<domain>`, with exactly that suffix, for the account step 8 creates |
   | Organization ID | The ID of step 2, `o-` and its letters and digits |
   | Budget alert email | `<mailbox>+ncode-budget@<domain>`, with exactly that suffix, off NCode Group's domains |
   | Path of the bastion CA certificate | The path of the PEM certificate of the certificate authority that issues the bastion's client certificate, outside every clone |
   | Common name of the bastion certificate | The common name in the subject of the bastion's client certificate |
   | State passphrase | The passphrase of step 5 |

   The AWS session lasts one hour, the permission set's session duration: when a command fails because the token
   expired, run `aws sso login` again in the same shell. When a member account uses a Region besides `<aws-region>`,
   also set `$env:TF_VAR_additional_regions`, such as to `'["eu-central-1"]'`: the service control policies deny every
   other Region to the member accounts, except for the global services.

   - Who: the owner.
   - Check: `aws sts get-caller-identity` prints the management account's ID.
7. **The override file.** Make the state folder, any folder of the owner's own outside every Git clone and every synced
   folder, such as the one this command makes, and print its full path:

   ```powershell
   (New-Item -ItemType Directory -Force "$HOME/.local/state/ncode-landing-zone").FullName
   ```

   Then create `bootstrap_override.tf` in `live/bootstrap` with that path in place of `<state folder>`, such as
   `/home/jane/.local/state/ncode-landing-zone/bootstrap.tfstate`: written out in full, since OpenTofu expands neither
   `~` nor `$HOME` there, and with forward slashes on Windows too. The first apply creates `bootstrap.tfstate` itself.
   The override keeps the state on the owner's machine and makes the passphrase method primary until the state moves;
   `.gitignore` keeps every `*_override.tf` out of Git:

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
   - Check: the plan imports the organization, at most turning its service control policies and its trusted access for
     CloudTrail and CloudFormation StackSets on, adds the account and the alias, and changes or destroys nothing
     else; after the apply, AWS Organizations lists `ncode-audit` as active, and a test message sent to
     `<mailbox>+ncode-audit@<domain>` arrives. AWS sends the account no invitation.
9. **The rest of the root.** Give the shell the IDs of the IAM Identity Center resources of step 3, which this apply
   adopts, then plan and apply without a target:

   ```powershell
   $env:TF_VAR_identity_center_import = [ordered]@{
     instance_arn       = Read-Host 'Instance ARN'
     identity_store_id  = Read-Host 'Identity store ID'
     group_id           = Read-Host 'Group ID of administrators'
     permission_set_arn = Read-Host 'ARN of AdministratorAccess'
   } | ConvertTo-Json -Compress
   tofu plan -out bootstrap.tfplan
   tofu apply bootstrap.tfplan
   ```

   Answer the `Read-Host` prompts from IAM Identity Center's console in `ncode-mgmt`:

   | Prompt | Answer |
   | --- | --- |
   | Instance ARN | Under *Settings*, the instance ARN, `arn:aws:sso:::instance/ssoins-` and 16 characters |
   | Identity store ID | Under *Settings*, the identity store ID, `d-` and 10 characters |
   | Group ID of administrators | Under *Groups*, the group `administrators`, its group ID |
   | ARN of AdministratorAccess | Under *Permission sets*, `AdministratorAccess`, its ARN |

   - Who: the owner.
   - Check: the plan imports the group `administrators`, the permission set `AdministratorAccess`, its managed policy
     and the group's assignment to `ncode-mgmt`, creates or replaces none of them, and changes none of them but to
     add the root's `source` tag to the permission set. Otherwise it only adds: the audit account's alias, the
     group's assignment to each member account, the state key and its alias, the state bucket and its settings, the
     trail key and its alias, the trail bucket and its settings, the organization trail, the four service control
     policies and their attachments to the organization's root, the budget, the bastion's trust anchor, profile,
     three roles and their policies in `ncode-mgmt`, and its two stack sets and their instances. After the apply,
     `tofu output state_bucket` prints `ncode-audit-tofu-state-` and the audit account's ID, AWS Organizations lists
     the four policies on the root, CloudTrail lists the trail `ncode-organization` as logging, CloudFormation's
     *StackSets* page shows the instances of `ncode-bastion-read` and `ncode-bastion-change` as current, and the AWS
     access portal lists `ncode-mgmt` and each member account with `AdministratorAccess`. Import the revocation
     list, as step 13 says, before the bastion first signs in.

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
    `aws sso login`, and set `TF_VAR_management_account_id`, `TF_VAR_aws_region`, `TF_VAR_audit_root_email`,
    `TF_VAR_budget_alert_email`, `TF_VAR_bastion_ca_certificate`, `TF_VAR_bastion_certificate_cn`,
    `TF_VAR_audit_account_id` and, where step 6 says, `TF_VAR_additional_regions`, as step 6 does; the passphrase and
    the organization ID aren't needed again. Run `tofu init`. While `tofu state list` lists no
    `aws_ssoadmin_permission_set.administrators`, also set `TF_VAR_identity_center_import` as step 9 does, so the apply
    adopts the IAM Identity Center resources. Then run `tofu plan -out bootstrap.tfplan`, review the plan,
    `tofu apply bootstrap.tfplan`, and delete `bootstrap.tfplan`. An account that joins the organization gets its
    entry in `member_accounts` in `main.tf` in the pull request that brings it in, so the apply assigns the
    administrators to it; the administrators' assignments are never made or removed in the console.
    - Who: the owner.
    - Check: the plan adds the administrators' assignment to each member account that has none and destroys or
      replaces no assignment, neither `aws_ssoadmin_account_assignment.administrators_management` nor an
      `aws_ssoadmin_account_assignment.administrators_member`; a `tofu plan` after the apply reports no changes,
      and the AWS access portal lists every account of the organization with `AdministratorAccess`.

### The Bastion's Access

The owner's bastion, one machine, reads every account and changes a workload account without a sign-in, through IAM
Roles Anywhere in `ncode-mgmt`
([ADR-1011](decisions/1011-the-bastion-reads-without-a-sign-in.md)). It uses `ncode-bastion-read` by default, and
`ncode-bastion-change` only when firefighting needs a change that the product's GitHub Actions can't make in time; the
code is brought in line through a pull request after each such change. The owner's certificate authority, outside
this repository, issues the bastion's client certificate, to a private key made on the bastion that never leaves it.

| Placeholder | Meaning |
| --- | --- |
| `<certificate file>` and `<key file>` | The bastion's client certificate and its private key, on the bastion |
| `<published crl file>` and `<crl file>` | The certificate authority's revocation list, as it publishes it and as PEM |
| `<CA certificate file>` | The PEM certificate of step 6, of the certificate authority that issues the client certificate |
| `<account>` and `<account ID>` | A member account's name, such as `ncode-identity`, and its ID |

13. **Import the revocation list,** after the apply that creates the trust anchor, in the shell of step 6 or 12. The
    publisher role imports it and does nothing else. `aws configure set` writes the role's profile into
    `~/.aws/config`, or the file `AWS_CONFIG_FILE` names. Where a tool generates that file, such as one that writes a
    profile for each account of the access portal, its next run drops the profile: write the same `role_arn`,
    `source_profile` and `region` under `[profile ncode-bastion-crl-publisher]` in the file that tool reads personal
    profiles from instead, and leave out the three `aws configure set` lines. The import takes the list as PEM, and a
    certificate authority usually publishes it as DER, which the `openssl` line converts; for a list published as PEM,
    write `-inform PEM` there:

    ```powershell
    aws configure set role_arn (tofu output -raw bastion_crl_publisher_role_arn) --profile ncode-bastion-crl-publisher
    aws configure set source_profile ncode-mgmt-admin --profile ncode-bastion-crl-publisher
    aws configure set region $env:TF_VAR_aws_region --profile ncode-bastion-crl-publisher
    $anchor = tofu output -raw bastion_trust_anchor_arn
    openssl crl -inform DER -in <published crl file> -CAfile <CA certificate file> -out <crl file>
    aws rolesanywhere import-crl --profile ncode-bastion-crl-publisher --name ncode-bastion --enabled --trust-anchor-arn $anchor --crl-data fileb://<crl file>
    ```

    - Who: the owner.
    - Check: `openssl` prints `verify OK`, and `aws rolesanywhere list-crls --profile ncode-mgmt-admin` lists
      `ncode-bastion`, enabled, with the trust anchor's ARN; note its CRL ID in the password manager for step 17.
14. **Set the bastion up.** Install AWS's signing helper, `aws_signing_helper`, on the bastion, and add these profiles
    to its `~/.aws/config`, with the ARNs `tofu output` prints for `bastion_trust_anchor_arn`, `bastion_profile_arn`,
    `bastion_read_role_arn` and `bastion_change_role_arn`, and a pair of member profiles for each member account, but
    only the read profile for `ncode-audit`:

    ```ini
    [profile ncode-bastion-read]
    credential_process = aws_signing_helper credential-process --certificate <certificate file> --private-key <key file> --trust-anchor-arn <trust anchor ARN> --profile-arn <profile ARN> --role-arn <read role ARN>
    region = <aws-region>

    [profile ncode-bastion-change]
    credential_process = aws_signing_helper credential-process --certificate <certificate file> --private-key <key file> --trust-anchor-arn <trust anchor ARN> --profile-arn <profile ARN> --role-arn <change role ARN>
    region = <aws-region>

    [profile <account>-read]
    role_arn = arn:aws:iam::<account ID>:role/ncode-bastion-read
    source_profile = ncode-bastion-read
    region = <aws-region>

    [profile <account>-change]
    role_arn = arn:aws:iam::<account ID>:role/ncode-bastion-change
    source_profile = ncode-bastion-change
    region = <aws-region>
    ```

    When the private key is held in the bastion's TPM without a password, add `--no-tpm-key-password` to both
    `credential_process` lines, as `aws_signing_helper credential-process --help` describes: without it they fail.

    - Who: the owner, on the bastion.
    - Check: `aws sts get-caller-identity --profile <account>-read` prints the member account's ID and an ARN with
      `ncode-bastion-read` in it, for each member account.
15. **Check what the bastion can and can't do,** from the bastion, in a workload account and in `ncode-audit`:
    - `aws secretsmanager list-secrets --profile <account>-read` lists the secrets' names, and
      `aws secretsmanager get-secret-value --secret-id <a secret's name> --profile <account>-read` fails with
      `AccessDeniedException` and an explicit deny in a service control policy; so does the same read with
      `--profile <account>-change`.
    - `aws sqs create-queue --queue-name ncode-bastion-check --profile <account>-read` fails with an access denied
      error: the read-only role changes nothing.
    - `aws iam create-user --user-name ncode-bastion-check --profile <account>-change` and
      `aws sts assume-role --role-arn arn:aws:iam::<account ID>:role/OrganizationAccountAccessRole --role-session-name check --profile <account>-change`
      both fail with an access denied error: the guardrails hold.
    - `aws iam get-role --role-name ncode-bastion-change --profile ncode-audit-read` fails with `NoSuchEntity`:
      `ncode-audit` has no change role.
    - `aws s3 ls s3://ncode-audit-cloudtrail-<audit account ID>/AWSLogs/ --recursive --profile ncode-audit-read` lists
      the trail's log files, and `aws s3 cp` of one of them to a local file succeeds.
    - The administrators, signed in through IAM Identity Center and reaching the account through
      `OrganizationAccountAccessRole`, still read the secret of the first check.
    - Who: the owner.
    - Check: each command answers as its line says.
16. **Renew the certificate** before it expires: make a new private key on the bastion, have the certificate authority
    issue a certificate to it with the same subject, and put both in place of the files the `credential_process` lines
    name. Then revoke the old certificate, as step 17 says.
    - Who: the owner, on the bastion and at the certificate authority.
    - Check: `aws sts get-caller-identity --profile ncode-bastion-read` prints the read-only role's ARN, and the new
      certificate's expiry date is the one the certificate authority issued.
17. **Revoke a certificate:** the certificate authority revokes it and publishes a new revocation list, and the
    publisher role updates the trust anchor's copy, in a shell signed in as step 12 says:

    ```powershell
    openssl crl -inform DER -in <published crl file> -CAfile <CA certificate file> -out <crl file>
    aws rolesanywhere update-crl --profile ncode-bastion-crl-publisher --crl-id <CRL ID> --crl-data fileb://<crl file>
    ```

    Sessions handed out before the update last up to an hour; step 18 ends them sooner.
    - Who: the owner.
    - Check: on the bastion, `aws sts get-caller-identity --profile ncode-bastion-read` with the revoked certificate
      fails with an access denied error.
18. **Cut the bastion off at once:** signed in as step 12 says, disable the trust anchor, whose ID ends the ARN that
    `tofu output -raw bastion_trust_anchor_arn` prints, then choose *Revoke active sessions* on `ncode-bastion-read`
    and `ncode-bastion-change` in IAM in `ncode-mgmt`, and on the roles of the same names in each member account the
    bastion used:

    ```powershell
    aws rolesanywhere disable-trust-anchor --profile ncode-mgmt-admin --trust-anchor-id <trust anchor ID>
    ```

    No apply turns the trust anchor back on: `aws rolesanywhere enable-trust-anchor` does, by hand, once the cause is
    dealt with.
    - Who: the owner.
    - Check: `aws rolesanywhere get-trust-anchor --trust-anchor-id <trust anchor ID> --profile ncode-mgmt-admin`
      shows `enabled` as false, and on the bastion `aws sts get-caller-identity --profile ncode-bastion-read` fails.

### Rollback

- A failed apply before the move leaves the local state as the last apply wrote it: correct the cause and run the same
  step again.
- A failed move leaves the local state in place: create the override file of step 7 again, run `tofu init -reconfigure`,
  check that `tofu plan` reports no changes, and try step 10 again.
- After the move, a bad apply is undone by restoring the state object's previous version: the bucket keeps each
  earlier version for 90 days.
- A service control policy that blocks work a member account needs is detached first: signed in to `ncode-mgmt`,
  open AWS Organizations, *Policies*, *Service control policies*, the policy, and detach it from the root. The pull
  request that corrects the policy attaches it again when the owner applies it.

## 2. Porkbun: NCode Group's Own Account and the Move of Its Domains

NCode Group's domains move from the personal Porkbun account that holds them into an account of NCode Group's own
([ADR-1004](decisions/1004-vendor-accounts-are-ncode-groups-own.md)). Porkbun pushes a domain into another Porkbun
account at no charge, and the receiving account accepts it within 72 hours
([Porkbun](https://kb.porkbun.com/article/72-how-to-push-a-domain-into-another-account), read 2026-12-31). A push
changes the account that holds the registration, not the domain's nameservers, so DNS and mail keep answering for a
domain whose zone another host serves. Porkbun's article doesn't say what becomes of the records of a zone Porkbun
itself hosts, those of `ncodeid.com`, `ncodeid.net`, `ncodeidentity.com` and `ncodeidentity.net`, so steps 5 and 7
record them and compare them after the push.

| Domains | Where they go |
| --- | --- |
| `ncode.io`, `nidentity.io`, `ncodegroup.com`, `ncodegroup.net`, `ncodeid.com`, `ncodeid.net`, `ncodeidentity.com`, `ncodeidentity.net` | They move into NCode Group's account |
| Every other domain in the personal account, the operator's personal and family domains | They stay where they are; this page names none of them |

A domain of NCode Group's that this table doesn't name gets a row here, in a pull request, before it moves.

### Open the Account

1. **Sign up** at porkbun.com with the login email `<mailbox>+ncode-porkbun@<domain>`, a username of NCode Group's own,
   and NCode Group's phone number and mailing address. Store the username and the password in the password manager.
   - Who: the owner.
   - Check: the owner signs in to the new account, and its account page shows the sub-address as its email.
2. **Secure the sign-in.** Under *Account*, *Security and sign-in*, register a passkey or a hardware security key, and
   create the one-time backup codes and keep them offline.
   - Who: the owner.
   - Check: signing in again asks for the security key, and the backup codes are in the offline store.
3. **Verify the account's identity.** Porkbun asks a new account to complete its ID verification before it takes part
   in an account transfer; ask Porkbun's support for it.
   - Who: the owner.
   - Check: Porkbun's support confirms the verification is complete.
4. **Add NCode Group's payment method,** so renewals never charge the personal account's card.
   - Who: the owner.
   - Check: the account's billing page lists NCode Group's card and no other.

### Move the Domains

5. **Record each domain as it is,** before the push: its nameservers, its DS records, its expiry date and whether
   auto-renew, the registrar lock and WHOIS privacy are on. For a domain whose nameservers are Porkbun's, also record
   its DNS records and its URL and email forwards from its *DNS* page. Keep the notes in the password manager, never
   in this repository.
   - Who: the owner.
   - Check: `nslookup -type=NS <domain> 1.1.1.1` and `nslookup -type=DS <domain> 1.1.1.1` print what the
     notes hold, for each domain in the table, and the notes of a domain whose nameservers are Porkbun's hold as many
     records as its *DNS* page lists and each forward.
6. **Push the first domain.** Start with `ncodegroup.net`, the one with the least traffic: in the personal account's
   *Domain Management*, open its *Details*, choose *Push Domain* under *Account Transfer*, enter the new account's
   username and submit.
   - Who: the owner, in the personal account.
   - Check: the push email reaches `<mailbox>+ncode-porkbun@<domain>`.
7. **Accept the push** with the email's *ACCEPT TRANSFER* link, within 72 hours, signed in to the new account.
   - Who: the owner, in the new account.
   - Check: the domain is listed in the new account and no longer in the personal one, and the two `nslookup` commands
     of step 5 print what its notes hold; for a domain whose nameservers are Porkbun's, its *DNS* page in the new
     account lists each record and forward step 5's notes hold.
8. **Push and accept the other seven domains,** one after another, as steps 6 and 7 do, once the first has moved and
   checks out.
   - Who: the owner.
   - Check: the new account lists the eight domains, and each one's nameservers and DS records match step 5's notes,
     and each domain whose nameservers are Porkbun's lists the records and forwards they hold.
9. **Bring each domain's settings back** to what step 5 recorded, then set the registrant contact to NCode Group's:
   auto-renew on, the registrar lock on and WHOIS privacy on.
   - Who: the owner, in the new account.
   - Check: `(Invoke-RestMethod https://rdap.org/domain/<domain>).status` includes `client transfer prohibited` for each
     of the eight domains.

### Rollback

- Before a push is accepted, cancel it in the personal account, or let its 72 hours lapse.
- After a domain has moved, push it back from the new account into the personal one with steps 6 and 7, the two
  accounts' roles swapped. Its nameservers don't change either way.
  - Who: the owner.
  - Check: the personal account lists the domain again, and its nameservers and DS records match step 5's notes.

## 3. Cloudflare: NCode Group's Own Account and the Move of Its Zones

NCode Group's zones, `ncode.io` and `nidentity.io`, move from the personal Cloudflare account that holds them into an
account of NCode Group's own, at no cost ([ADR-1004](decisions/1004-vendor-accounts-are-ncode-groups-own.md)).
Cloudflare moves a zone by adding it to the receiving account and pointing the registrar's nameservers at that
account's pair: DNSSEC comes off first, the DNS records are exported and imported, certificates are issued again, and
the old account marks its zone *Moved Away*, then *Deleted* seven days later
([Cloudflare](https://developers.cloudflare.com/fundamentals/manage-domains/move-domain/), read 2026-12-31). Both
accounts answer with the same records while the nameservers change, so the move interrupts neither zone's DNS; only
DNSSEC is off, for a few hours. Every other zone of the personal account stays there.

These reach the personal account and follow the zones:

- `NCodeGroup/identity-platform`'s `live/bootstrap` root names the account by its `cloudflare_account_id` and holds
  `nidentity.io`'s zone, its DNSSEC, CAA and DMARC records and the scoped API tokens it mints for CI, which it stores
  in AWS SSM.
- Its `live/global` root holds `nidentity.io`'s Email Routing: its settings, its destination address and its rules.
- The short-lived bootstrap token the platform's runbook makes for each of its applies.
- Any other API token, Email Routing rule, redirect rule or Worker route of the personal account that names either
  zone, which step 3 lists.

The platform's zone, records, DNSSEC and tokens stay in the platform's repository, which re-points its roots at the
new account in a change of its own.

### Open the Account

1. **Create the account** under the owner's own Cloudflare login: under *Accounts*, *Create Account*, named
   `NCode Group`, on the Free plan, which needs no payment method. Cloudflare refuses a sub-address of an email that
   already has a login, so the owner's login uses the recovery mailbox itself, as
   [ADR-1003](decisions/1003-owner-logins-use-recovery-sub-addresses.md) decision 3 allows. One login can create up to
   five more Free accounts once it is seven days old
   ([Cloudflare](https://developers.cloudflare.com/fundamentals/account/create-account/), read 2027-01-01), and each
   account has its own zones, members, billing and account-owned tokens.
   - Who: the owner.
   - Check: the dashboard's account list shows `NCode Group` beside the personal account, and it holds no zone.
2. **Secure the sign-in,** which opens both accounts. Under *My Profile*, *Authentication*, add a hardware security key
   or a passkey as the two-factor method, and keep the backup codes offline. The second owner's login is a member of their own, added by
   the account's members as code, never this login.
   - Who: the owner.
   - Check: signing in again asks for the security key, and the backup codes are in the offline store.

### Prepare the Move

3. **List what reaches each zone** in the personal account: its API tokens, account-owned and user-owned, its Email
   Routing rules and destination addresses, its redirect and page rules, its Worker routes and its subscriptions. Keep
   the list in the password manager's notes.
   - Who: the owner.
   - Check: the notes have a line for each item the personal account's dashboard shows for `ncode.io` and
     `nidentity.io`.
4. **Export each zone's DNS records** from the personal account's *DNS*, *Records*, *Import and Export*, and keep the
   two files outside every clone.
   - Who: the owner.
   - Check: each file holds as many records as the zone's *DNS* page lists.
5. **Turn DNSSEC off,** for one zone at a time, `ncode.io` first, since step 7 adds `nidentity.io` only once
   `ncode.io` is active. Delete the zone's DS records from `local.domains` in `live/registrar/main.tf`, in a pull
   request, and apply it once it merges, as section 8's step 6 says; wait at least two hours from when the `.io`
   registry stops listing them, twice the one-hour TTL of a DS record in `.io` (read 2026-12-31); then disable DNSSEC
   in the zone of the personal account.
   - Who: the owner.
   - Check: `nslookup -type=DS <zone> 1.1.1.1` finds no DS record, and the zone's *DNSSEC* page in the personal
     account reads *Disabled*.

### Move Each Zone

6. **Add `ncode.io` to the new account** on the Free plan, and import step 4's file for it instead of the records
   Cloudflare finds by scanning. Copy the zone's settings, rules and Email Routing that step 3 listed.
   - Who: the owner.
   - Check: the new zone's records match step 4's file, record for record, and it is *Pending*.
7. **Add `nidentity.io` to the new account** once `ncode.io` is active there, since Cloudflare refuses a new account a
   second pending zone (error 1118, seen 2027-01-01), through the platform's repository: its owner applies the change that
   points its roots' `cloudflare_account_id` at the new account, which creates the zone, its records, its Email
   Routing and its CI tokens there.
   - Who: the owner, through the platform repository's own change.
   - Check: the new zone is *Pending* and its records match step 4's file for `nidentity.io`.
8. **Point the nameservers at the new account,** one zone at a time, `ncode.io` first: replace the zone's nameservers
   in `local.domains` in `live/registrar/main.tf` with the pair the new account assigns it, in a pull request, apply it
   once it merges, as section 8's step 6 says, then choose *Re-check now* on the zone's *Overview*.
   - Who: the owner.
   - Check: `nslookup -type=NS <zone> 1.1.1.1` prints the new pair, and the zone reads *Active* in the new account and
     *Moved Away* in the personal one.
9. **Check the certificates.** Cloudflare issues a zone's edge certificates again in the new account once the zone is
   active.
   - Who: the owner.
   - Check: each host of the zone that served HTTPS before the move answers with a valid certificate, such as
     `Invoke-WebRequest https://<host> -Method Head` without an error.
10. **Turn DNSSEC on** in each zone of the new account, and add the DS record it shows to the zone's `ds_records` in
    `local.domains` in `live/registrar/main.tf`, in a pull request, and apply it once it merges, as section 8's step 6
    says.
    - Who: the owner.
    - Check: `nslookup -type=DS <zone> 1.1.1.1` prints the new DS record, and the zone's *DNSSEC* page reads *Active*.
11. **Retire what reached the old zones:** revoke each API token step 3 listed that names them, the platform's CI
    tokens included once the platform's roots have minted their replacements, and cancel any add-on or subscription
    on the old zones.
    - Who: the owner.
    - Check: the personal account's *API Tokens* page lists no token that names either zone, and the platform's next
      CI run passes with the new tokens.

### The Bastion's Tokens

12. **Make the two tokens** of
    [ADR-1014](decisions/1014-the-bastion-reads-cloudflare-with-one-token-and-changes-it-with-another.md) in NCode
    Group's account, under *Manage Account*, *Account API Tokens*, each for that account and all its zones, expiring
    after a year. `ncode-bastion-read` has these permissions, each *Read*:
    - Zone: Analytics, Bot Management, Cache Settings, Config Settings, Custom Errors, Custom Pages, DNS, Dynamic URL
      Redirects, Email Routing Rules, Email Security DMARC Reports, Firewall Services, Health Checks, HTTP DDoS Managed
      Ruleset, Load Balancers, Managed headers, Origin, Page Rules, Response Compression, SSL and Certificates, Workers
      Routes, Zone, Zone DNS Settings, Zone Settings, Zone Transform Rules and Zone WAF.
    - Account: Account Analytics, Account API Tokens, Account DNS Settings, Account Firewall Access Rules, Account Rule
      Lists, Account Rulesets, Account WAF, Account: SSL and Certificates, Audit Logs, Billing, Email Routing Addresses,
      Load Balancing: Monitors and Pools, Mass URL Redirects, Notifications, Registrar Domains and Transform Rules; and
      the metadata of D1, Pages, Queues, Workers, Workers KV Storage and Workers R2 Storage.

    `ncode-bastion-change` has those too, and *Write* on the same zone permissions but Analytics, Email Security DMARC
    Reports, Workers Routes and Zone; the zone permission Cache Purge; and *Write* on the account's Firewall Access Rules,
    Rule Lists, Rulesets, WAF, Load Balancing: Monitors and Pools, Mass URL Redirects and Transform Rules. Never give
    either one *Account Settings*, which also reads Turnstile's secrets.
    - Who: the owner.
    - Check: *Account API Tokens* lists both, each with its expiry date and NCode Group's account alone.
13. **Keep them on the bastion,** each in a file with mode 600 that sets `CLOUDFLARE_ACCOUNT_ID` and
    `CLOUDFLARE_API_TOKEN`: the read token in `~/.config/ncode/cloudflare.env`, which the bastion's `tofu` command loads
    in NCode Group's clones, and the change token in `~/.config/ncode/change/cloudflare.env`, which nothing loads by
    itself. To make a justified change, load the change token in one PowerShell, and close it afterwards:

    ```powershell
    $file = Join-Path $HOME '.config/ncode/change/cloudflare.env'
    $env:CLOUDFLARE_API_TOKEN = (Get-Content -Raw -LiteralPath $file | ConvertFrom-StringData).CLOUDFLARE_API_TOKEN.Trim("'")
    ```

    - Who: the owner, on the bastion.
    - Check: with the read token, listing a zone's DNS records succeeds and adding one is refused; with the change token,
      adding and deleting a test record succeeds, and adding an API token is refused.
14. **Replace both each year,** before they expire: *Roll* each token on the same page, write its new value over its
    file, and set its new expiry date. Delete a token there at once when it may have been taken, then compare each zone's
    records with their code or the last export, and read the account's *Audit Log* for what the token did.
    - Who: the owner.
    - Check: step 13's check passes with the new values, or the page no longer lists the deleted token.

### Rollback

- Before step 8, delete the zone from the new account: nothing points at it yet.
- After step 8, and within the seven days the old zone stays *Moved Away*, put the personal account's nameserver pair
  back in `local.domains` in `live/registrar/main.tf`, in a pull request, and apply it once it merges, as section 8's
  step 6 says; choose *Re-check now* on the old zone, and turn its DNSSEC on again with step 10, in the personal
  account.
  - Who: the owner.
  - Check: `nslookup -type=NS <zone> 1.1.1.1` prints the personal account's pair, and the old zone reads *Active*.

## 4. nuget.org: the `NCode` Account

The `NCode` account on nuget.org holds the `NCode` package ID prefix and owns NCode Group's packages. A nuget.org
organization has one or more administrators, each a member signed in with an account of their own; a user account can
be transformed into an organization, which can't be undone
([nuget.org](https://learn.microsoft.com/en-us/nuget/nuget-org/organizations-on-nuget-org), read 2026-12-31).
nuget.org signs people in with a Microsoft account and requires two-factor authentication on every account.

1. **The owner's own sign-in.** The owner signs in to nuget.org with a user account of their own, through a Microsoft
   account that has a passkey or a hardware security key, and keeps its recovery code offline.
   - Who: the owner.
   - Check: the Microsoft account's security page lists the passkey or the key.
2. **`NCode` as an organization.** When `NCode` is a user account, transform it into an organization from *Manage
   Organizations*, *Transform your account to an organization*, naming the owner's own user account as its
   administrator. Set the organization's email to `<mailbox>+ncode-nuget@<domain>`.
   - Who: the owner.
   - Check: *Manage Organizations* lists `NCode` as an organization with the owner as its administrator, and the
     `NCode` profile still lists NCode Group's packages.
3. **The second owner,** once one joins: they sign in to nuget.org with a user account of their own, as step 1 does,
   and the owner adds that account to `NCode` as an *Administrator* by its user name. An organization can have several
   administrators, so neither owner takes over from the other.
   - Who: the second owner, then the owner.
   - Check: the organization's members page lists two administrators.

## 5. npm: the `@ncodegroup` Scope

The `ncodegroup` organization on npm owns the `@ncodegroup` scope. Its owners are each an npm user account of their
own; npm's two-factor authentication takes a security key, which can be a passkey such as Touch ID or Windows Hello,
and an organization's owner can require it of every member
([npm](https://docs.npmjs.com/requiring-two-factor-authentication-in-your-organization), read 2026-12-31).

1. **The owner's own sign-in.** The owner's npm user account, with the email `<mailbox>+ncode-npm@<domain>`, turns on
   two-factor authentication with a security key, and keeps its recovery codes offline.
   - Who: the owner.
   - Check: the account's settings page shows two-factor authentication enabled with a security key.
2. **The organization.** When `ncodegroup` doesn't exist, the owner creates it from the account's menu, *Add an
   Organization*, on the free plan for public packages. Then, on its *Members* page, the owner chooses *Enable 2FA
   Enforcement*.
   - Who: the owner.
   - Check: the organization's *Members* page shows two-factor authentication as required, and the owner with the
     *owner* role.
3. **The second owner,** once one joins: they turn on two-factor authentication on their own npm user account, as
   step 1 does, and the owner invites that account to `ncodegroup` with the *owner* role. An organization can have
   several owners, so neither owner takes over from the other.
   - Who: the second owner, then the owner.
   - Check: the organization's *Members* page lists two members with the *owner* role.

## 6. Porkbun: the Account's Settings and Its Second Owner

The settings of NCode Group's Porkbun account, which section 2 opens. Section 8's root sets each domain's nameservers
and DS records through Porkbun's API, with a key that can't purchase
([ADR-1013](decisions/1013-the-registrar-root-applies-with-a-porkbun-api-key.md)). Turning auto-renew on needs a key
that may purchase, so auto-renew, the contacts, the registrar lock, WHOIS privacy and each domain's API access stay on
the website, and these steps set them ([ADR-1008](decisions/1008-split-with-identity-platform.md)). A Porkbun account
has one owner; an *Authorized User*, another Porkbun account the owner grants access, manages every domain's DNS and
renewals but can't push, transfer or unlock a domain, change WHOIS privacy or change the account's password or contacts
([Porkbun](https://kb.porkbun.com/article/242-subaccounts-vs-authorized-users), read 2026-12-31).

1. **The account's sign-in settings.** Under *Account*, *Security and sign-in*: sign-in alerts on, codes for a new
   device on, and *Require ID verification to recover your account* on, through Porkbun's support, so no emailed or
   texted code alone can take the account over.
   - Who: the owner.
   - Check: the *Security and sign-in* page shows each of the three on.
2. **Each domain's settings,** for each domain section 2 moves: auto-renew on, the registrar lock on, WHOIS privacy on,
   API access on, which section 8's root needs, the Cloudflare integration not connected, and Afternic's fast
   transfer opt-ins off.
   - Who: the owner.
   - Check: each domain's *Details* show those settings, and
     `(Invoke-RestMethod https://rdap.org/domain/<domain>).status` includes `client transfer prohibited`.
3. **The second owner,** once one joins: they open a Porkbun account of their own, with a passkey or a hardware
   security key, and the owner grants it access to NCode Group's account as an *Authorized User*.
   - Who: the second owner, then the owner.
   - Check: the account's *Authorized Users* list shows the second owner's account.
4. **The takeover,** when the second owner has to become the account's owner: the owner changes the account's email to
   a sub-address of the second owner's recovery mailbox and its phone number to the second owner's; the second owner
   resets the password, registers their own security key and backup codes, and removes the owner's keys and the
   owner's *Authorized User* access, if the owner had one. Without the owner, the second owner asks Porkbun's support
   to hand the account over through its ID verification.
   - Who: the owner and the second owner, or the second owner and Porkbun's support.
   - Check: the account's page shows the second owner's email and phone, and its sign-in alerts reach the second
     owner's mailbox.

## 7. Every Month: The Invoices of the Vendors Without a Budget Alert

A vendor that bills NCode Group but offers no budget alert and no spending limit is listed here, and its invoice is
read each month ([ADR-1007](decisions/1007-budget-alerts-at-every-billing-vendor.md)).

| Vendor | What it bills |
| --- | --- |
| Porkbun | Domain renewals and any purchase on NCode Group's account |
| Microsoft 365 | The mail tenant's subscriptions |

nuget.org bills nothing, and npm bills nothing for an organization of public packages, so neither is listed.

1. **Read each invoice** in the first week of each month: open the vendor's billing page, and compare each charge with
   what NCode Group expects, the renewals due that month and the subscriptions it holds.
   - Who: the owner.
   - Check: the owner's notes record the month, each vendor's total and that every charge was expected.
2. **An unexpected charge** is treated as a sign of a compromised account: sign in, review the account's recent
   sign-ins and its *Authorized Users* or members, change the password, and dispute the charge with the vendor.
   - Who: the owner.
   - Check: the owner's notes record what the charge was and what was done.

## 8. Porkbun: the Registrar Root

[`live/registrar`](../live/registrar/README.md) sets the nameservers and the DS records of each domain of section 2's
table through Porkbun's API, from the list `local.domains` in its `main.tf`, with an API key the owner applies with and
no workflow holds ([ADR-1013](decisions/1013-the-registrar-root-applies-with-a-porkbun-api-key.md)). Its state is in
the audit account's bucket, so section 1's applies come first. Turning auto-renew on needs a key that may purchase, so
section 6 keeps auto-renew, the contacts, the registrar lock, WHOIS privacy and each domain's API access. A push into
another account keeps a domain's nameservers and DS records, so the root applies the same before and after section 2's
move; only the key it applies with changes.

1. **Make the key** in NCode Group's account, once section 2 has moved the domains: under *Account*, *API Access*,
   create a key named `ncode-registrar` with the permission `domains` alone besides `read`, which every key has, and
   leave its domain list and its IP list empty, as ADR-1013 decision 2 says. Never give it `purchase`, `funding` or
   `account`. Store its two parts in the password manager.
   - Who: the owner.
   - Check: the key's settings list the permissions `read` and `domains` and no other.
2. **Keep it on the bastion,** in a file outside every clone that only the bastion's user can read. The bastion's
   `tofu` command loads it in NCode Group's clones alone, and a variable the shell already sets wins over it:

   ```powershell
   $file = Join-Path $HOME '.config/ncode/porkbun.env'
   New-Item -ItemType Directory -Force -Path (Split-Path $file) | Out-Null
   New-Item -ItemType File -Force -Path $file | Out-Null
   chmod 600 $file
   @(
     "PORKBUN_API_KEY='$(Read-Host -MaskInput 'API key')'"
     "PORKBUN_SECRET_API_KEY='$(Read-Host -MaskInput 'Secret API key')'"
   ) | Set-Content -LiteralPath $file
   ```

   - Who: the owner, on the bastion.
   - Check: `ls -l $file` shows `-rw-------` and the bastion's user, and no other copy of the key is on the bastion.
3. **A key for one apply,** from any machine but the bastion, or from the personal account before section 2's move:
   make a key as step 1 does, in the account that holds the domains, enter it in step 4's shell, and delete it under
   *API Access* once the apply is done.
   - Who: the owner.
   - Check: *API Access* lists no key but `ncode-registrar`.
4. **The shell.** Open a new PowerShell in the clone's `live/registrar` folder and give it the credentials and the
   values the root reads, for this shell only:

   ```powershell
   $env:AWS_PROFILE = 'ncode-mgmt-admin'
   aws sso login
   $env:TF_VAR_aws_region = Read-Host 'Region'
   $env:TF_VAR_audit_account_id = Read-Host 'Audit account ID'
   tofu init
   ```

   Answer `Region` with `<aws-region>` and `Audit account ID` with the 12 digits of `ncode-audit`'s account ID. On the
   bastion, `tofu` loads the Porkbun key from step 2's file. With step 3's key, first set `$env:PORKBUN_API_KEY` and
   `$env:PORKBUN_SECRET_API_KEY` with `Read-Host -MaskInput`.
   - Who: the owner.
   - Check: `tofu init` reports that OpenTofu has been successfully initialized.
5. **The first apply adopts** what each domain has, and so does the first apply after a domain joins `local.domains`:
   in step 4's shell, run `$env:TF_VAR_import_existing = 'true'`, `tofu plan -out registrar.tfplan`, review the plan,
   run `tofu apply registrar.tfplan`, delete `registrar.tfplan`, and run `Remove-Item Env:TF_VAR_import_existing`.
   - Who: the owner.
   - Check: the plan imports each domain's nameservers and each DS record, and adds, changes and destroys nothing; when
     it shows a change, such as a DS record's digest in another letter case than Porkbun holds, apply nothing and
     correct `local.domains` to what Porkbun holds, in a pull request. A `tofu plan` after the apply reports no
     changes.
6. **Each later apply,** once its pull request has merged: in step 4's shell, run `tofu plan -out registrar.tfplan`,
   review the plan, run `tofu apply registrar.tfplan`, and delete `registrar.tfplan`.
   - Who: the owner.
   - Check: the plan changes only what the pull request changed, and `nslookup -type=NS <domain> 1.1.1.1` and
     `nslookup -type=DS <domain> 1.1.1.1` print what `local.domains` holds once the old records' TTL has passed.
7. **Switch to NCode Group's key** once section 2 has moved the domains: turn each domain's API access on as section
   6's step 2 says, make and keep the key with steps 1 and 2, and run `tofu plan` in step 4's shell.
   - Who: the owner.
   - Check: the plan reports no changes.
8. **Replace the key** each year, and whenever the bastion changes: make a new key as step 1 does, write it over the
   file with step 2, run `tofu plan` in step 4's shell, and delete the old key under *API Access*.
   - Who: the owner.
   - Check: the plan reports no changes, and *API Access* lists one key, the new one.
9. **Revoke the key** at once when it may have been taken: delete it under *API Access*, or revoke it from the bastion
   with its own credentials and delete step 2's file:

   ```powershell
   $file = Join-Path $HOME '.config/ncode/porkbun.env'
   $key = Get-Content -Raw -LiteralPath $file | ConvertFrom-StringData
   $body = @{
     apikey       = $key.PORKBUN_API_KEY.Trim('"''')
     secretapikey = $key.PORKBUN_SECRET_API_KEY.Trim('"''')
     confirm      = 'revoke'
   } | ConvertTo-Json
   Invoke-RestMethod -Method Post -Uri https://api.porkbun.com/api/json/v3/apikey/revoke -Body $body -ContentType application/json
   Remove-Item -LiteralPath $file
   ```

   Then compare each domain with `local.domains` as step 6's check does, and read the contacts, auto-renew and
   transfer settings of every domain the account holds on the website, since the key could change them from any
   address.
   - Who: the owner.
   - Check: *API Access* no longer lists the key, and each domain's nameservers and DS records match `local.domains`.

## 9. AWS: `nidentity-platform` Joins the Organization as `ncode-identity`

The platform's AWS account, `nidentity-platform`, which holds the hosted platform's state, backups and secrets, moves
into NCode Group's organization by AWS Organizations' direct account transfer
([ADR-1002](decisions/1002-an-aws-organization-of-its-own.md) decision 3) and becomes `ncode-identity`, with the IAM
account alias of the same name ([ADR-1006](decisions/1006-aws-accounts-and-service-control-policies.md) decision 4).
The organization invites the account and the account accepts, with no standalone step between: accepting moves it out
of the organization that holds it now, the old organization, and may ask for a one-time code that AWS sends to its
root email, valid for 15 minutes
([AWS](https://aws.amazon.com/about-aws/whats-new/2025/11/aws-organizations-direct-account-transfers/), read
2027-01-01). The account keeps its ID and every resource in it.
[Identity#751](https://github.com/NCodeGroup/Identity/issues/751) renames the platform's resources inside the account
and keeps a resource prefix of their own, so the transfer renames the account alone.

Section 1's applies come first, and AWS accepts no transfer into an organization less than seven days old. The four
service control policies of section 1 bind the account the moment it joins, so steps 1 to 7 ready it for them, and
the owner reaches it through `OrganizationAccountAccessRole` from `ncode-mgmt` until step 12 assigns the
administrators to it.

| Placeholder | Meaning |
| --- | --- |
| `<platform profile>` | The owner's AWS CLI profile that reaches `nidentity-platform` before the transfer, through the old organization's sign-in |
| `<platform account ID>` | The 12 digits of the platform account's ID, which the transfer keeps |
| `<management account ID>` | The 12 digits of `ncode-mgmt`'s account ID |
| `<platform prefix>` | The prefix of the platform's resources inside the account, such as `nidentity-platform` until Identity#751 renames them |

### Before the Transfer

1. **Pick the time.** Transfer while no run of `identity-platform`'s `deploy` workflow is in progress and none of
   Identity#751's renames is half applied: before its first rename or after its last. Steps 3 to 6 read the account
   as it is then.
   - Who: the owner.
   - Check: `gh run list --repo NCodeGroup/identity-platform --workflow deploy.yml --status in_progress` prints no run,
     and every rename of Identity#751 that has started has also been applied.
2. **The root user's tasks.** `ncode-guardrails` denies the account's root user every action once the account joins,
   so sign in as the root user now and:
   - name the account `ncode-identity` on its account page;
   - set its root email to `<mailbox>+ncode-identity@<domain>`, where the transfer's one-time code then goes
     ([ADR-1003](decisions/1003-owner-logins-use-recovery-sub-addresses.md) gives each account a sub-address of its
     own);
   - give the root user a passkey or a hardware security key as its MFA device, and delete any access key it has;
   - complete the account's sign-up, with its phone verification, and give it NCode Group's payment method and
     contact information, so it can stand alone, which the rollback needs.
   - Who: the owner, signed in as the account's root user.
   - Check: the account page shows the name `ncode-identity` and the sub-address, the root user's security credentials
     list an MFA device and no access key, and a test message sent to the sub-address arrives.
3. **The alias and the way in.** In a new PowerShell, set the account's IAM account alias, and give `ncode-mgmt` the
   role `OrganizationAccountAccessRole`, which the owner reaches the account through until step 12:

   ```powershell
   $env:AWS_PROFILE = '<platform profile>'
   aws iam list-account-aliases --query 'AccountAliases' --output text
   aws iam create-account-alias --account-alias ncode-identity
   aws iam get-role --role-name OrganizationAccountAccessRole --query 'Role.AssumeRolePolicyDocument'
   ```

   When `list-account-aliases` prints another alias, delete it first with
   `aws iam delete-account-alias --account-alias <that alias>`. When `get-role` fails with `NoSuchEntity`, as in an
   account that was invited into the old organization, create the role, with `<management account ID>` written out in
   the trust policy:

   ```powershell
   $trust = Join-Path ([IO.Path]::GetTempPath()) 'ncode-identity-trust.json'
   @'
   {
     "Version": "2012-10-17",
     "Statement": [
       {
         "Effect": "Allow",
         "Principal": { "AWS": "arn:aws:iam::<management account ID>:root" },
         "Action": "sts:AssumeRole"
       }
     ]
   }
   '@ | Set-Content -LiteralPath $trust
   aws iam create-role --role-name OrganizationAccountAccessRole --assume-role-policy-document "file://$trust"
   aws iam attach-role-policy --role-name OrganizationAccountAccessRole --policy-arn arn:aws:iam::aws:policy/AdministratorAccess
   Remove-Item -LiteralPath $trust
   ```

   When the role exists, add `arn:aws:iam::<management account ID>:root` to the principals of the trust policy
   `get-role` prints, keep the old organization's, which step 13 removes, save it to the file `$trust` names, as the
   block above saves its policy, write it back with
   `aws iam update-assume-role-policy --role-name OrganizationAccountAccessRole --policy-document "file://$trust"`,
   then delete the file with `Remove-Item -LiteralPath $trust`.
   Then add the profile the owner reaches the account with:

   ```powershell
   aws configure set role_arn arn:aws:iam::<platform account ID>:role/OrganizationAccountAccessRole --profile ncode-identity-org-access
   aws configure set source_profile ncode-mgmt-admin --profile ncode-identity-org-access
   aws configure set region <aws-region> --profile ncode-identity-org-access
   ```

   - Who: the owner.
   - Check: `aws iam list-account-aliases` prints `ncode-identity` alone, and, after `aws sso login` for
     `ncode-mgmt-admin`, `aws sts get-caller-identity --profile ncode-identity-org-access` prints
     `<platform account ID>` and an ARN with `OrganizationAccountAccessRole` in it.
4. **The Regions,** which `ncode-regions` bounds to `<aws-region>` and the Regions in section 1's
   `additional_regions`. With `<platform profile>`, list each bucket with its Region, then each customer KMS key alias
   and each SSM parameter in each Region the account has enabled, and read the platform's `AWS_REGION` variable in
   GitHub:

   ```powershell
   aws s3api list-buckets --query 'Buckets[].[Name,BucketRegion]' --output text
   foreach ($region in (aws ec2 describe-regions --query 'Regions[].RegionName' --output text) -split '\s+') {
     $keys = (aws kms list-aliases --region $region --query 'Aliases[].AliasName' --output text) -split '\s+' |
       Where-Object { $_ -and $_ -notlike 'alias/aws/*' }
     $parameters = (aws ssm describe-parameters --region $region --query 'Parameters[].Name' --output text) -split '\s+' |
       Where-Object { $_ }
     if ($keys -or $parameters) { "${region}: $(@($keys) + @($parameters) -join ', ')" }
   }
   gh variable get AWS_REGION --repo NCodeGroup/identity-platform
   ```

   - Who: the owner.
   - Check: every bucket's Region, every Region the loop prints and the variable are `<aws-region>` or in
     `additional_regions`. One that isn't stops the transfer until its resources move, or until a pull request adds
     its Region to `additional_regions` and the owner applies it as section 1's step 12 says.
5. **IAM users, access keys and trust anchors,** which `ncode-guardrails` bounds. Once the account joins, nobody
   creates an IAM user or an access key there, so no key can be rotated, and only the administrators, signed in
   through the access portal after step 12, create, change, turn on or off or delete an IAM Roles Anywhere trust
   anchor. With `<platform profile>`, list what the account has, the trust anchors in each Region of step 4's check:

   ```powershell
   foreach ($user in (aws iam list-users --query 'Users[].UserName' --output text) -split '\s+' | Where-Object { $_ }) {
     foreach ($key in (aws iam list-access-keys --user-name $user --query 'AccessKeyMetadata[].AccessKeyId' --output text) -split '\s+' | Where-Object { $_ }) {
       "${user}: $key last used $(aws iam get-access-key-last-used --access-key-id $key --query 'AccessKeyLastUsed.LastUsedDate' --output text)"
     }
     "${user}: IAM user"
   }
   aws rolesanywhere list-trust-anchors --region <aws-region> --query 'trustAnchors[].[name,enabled]' --output text
   ```

   Each access key still in use is replaced before the transfer by a sign-in through IAM Identity Center or by OIDC,
   and the owner then deletes it and each IAM user nothing uses
   ([ADR-1006](decisions/1006-aws-accounts-and-service-control-policies.md) decision 5 signs people in through IAM
   Identity Center and pipelines through OIDC). Each trust anchor the account has, such as the lab host's, which
   Identity#1351 made by hand, keeps working, and after the transfer only the administrators change it. The platform's
   module `aws-roles-anywhere-role` makes a trust anchor, and no root under `identity-platform`'s `live/` uses it yet:
   a root that does is applied by the administrators, since its pipeline's apply role can't make one there.
   - Who: the owner.
   - Check: the owner's notes list each IAM user, access key and trust anchor the commands print, and each access key
     left has no use the platform still needs.
6. **The platform's pipeline,** whose plan and apply roles no policy may block. Print the actions each role's policy
   allows, with `<platform profile>`:

   ```powershell
   foreach ($role in 'plan', 'apply-lab', 'apply-production') {
     aws iam get-role-policy --role-name "<platform prefix>-$role" --policy-name "<platform prefix>-$role" --query 'PolicyDocument.Statement[].Action' --output text
   }
   ```

   The roles' policies, in `identity-platform`'s `live/bootstrap/ci_access.tf`, allow these actions, compared with the
   four policies in [main.tf](../live/bootstrap/main.tf):

   | Actions | On | The four policies |
   | --- | --- | --- |
   | `sts:AssumeRoleWithWebIdentity`, the workflow's way into a role | The role | `ncode-regions` exempts `sts:*`, a global service; no other policy names it |
   | `s3:ListBucket`, `s3:GetObject`, `s3:PutObject`, `s3:DeleteObject` | The platform's state bucket, in `<aws-region>` | Allowed in `<aws-region>`; `ncode-trail` denies deleting objects only in the trail's bucket |
   | `kms:Decrypt`, `kms:Encrypt`, `kms:GenerateDataKey` | The platform's state key and secrets key | `ncode-regions` exempts `kms:*`; `ncode-bastion` denies decrypting only to the bastion's roles |
   | `ssm:GetParameter`, `ssm:GetParameters`, `ssm:GetParametersByPath` | The platform's parameters, in `<aws-region>` | Allowed in `<aws-region>`; `ncode-bastion` denies them only to the bastion's roles |

   `ncode-guardrails` denies none of them.
   - Who: the owner.
   - Check: each action the commands print is in the table. One that isn't is compared with the four policies in the
     same way, and one they deny stops the transfer until the role's policy or the service control policy changes, in
     a pull request of its own.
7. **What the old organization gives the account,** which stops at the transfer: its access portal no longer lists
   the account, and a role that its stack sets or its bastion use there stops reaching it. The old organization's
   service control policies must allow the account `organizations:AcceptHandshake` and
   `organizations:LeaveOrganization`, which accepting needs, and no bucket, key or role policy of the platform may
   name the old organization with `aws:PrincipalOrgID` or `aws:ResourceOrgID`, which would deny access once it moves.
   - Who: the owner, in the old organization's management account.
   - Check: no service control policy on the account in the old organization denies either action, and no policy of
     the platform's buckets, keys and roles holds `aws:PrincipalOrgID` or `aws:ResourceOrgID`.

### The Transfer

8. **Invite the account** from `ncode-mgmt`:

   ```powershell
   $env:AWS_PROFILE = 'ncode-mgmt-admin'
   aws sso login
   aws organizations invite-account-to-organization --target Id=<platform account ID>,Type=ACCOUNT --notes 'nidentity-platform joins as ncode-identity'
   ```

   - Who: the owner.
   - Check: `aws organizations list-handshakes-for-organization --query 'Handshakes[].[Id,State]' --output text`
     lists the invitation as `OPEN`; note its ID, `h-` and its letters and digits.
9. **Accept it** from the account, in the shell of step 3:

   ```powershell
   $env:AWS_PROFILE = '<platform profile>'
   aws organizations list-handshakes-for-account --query 'Handshakes[].[Id,State,Resources[].Type]' --output text
   aws organizations accept-handshake --handshake-id <handshake ID>
   ```

   When the handshake's resources list `VERIFICATION_METHOD`, AWS sends a one-time code to
   `<mailbox>+ncode-identity@<domain>`: run `accept-handshake` with `--one-time-passcode <code>` added within 15
   minutes. `aws organizations resend-one-time-passcode --resource-id <handshake ID>` sends a new code, up to three
   times, and the new one replaces the old.
   - Who: the owner.
   - Check: `aws organizations describe-account --account-id <platform account ID> --profile ncode-mgmt-admin --query 'Account.[Name,Status]' --output text`
     prints `ncode-identity` and `ACTIVE`, `aws sts get-caller-identity --profile ncode-identity-org-access` still
     prints `<platform account ID>`, and CloudFormation's *StackSets* page in `ncode-mgmt` shows the instances of
     `ncode-bastion-read` and `ncode-bastion-change` in the account as current.

### Right After the Transfer

10. **The platform still deploys.** Re-run the latest scheduled run of `identity-platform`'s `deploy` workflow, which
    only plans. Never start a run by hand for this check: a run started by hand on `main` also applies.

    ```powershell
    $run = gh run list --repo NCodeGroup/identity-platform --workflow deploy.yml --event schedule --branch main --limit 1 --json databaseId --jq '.[0].databaseId'
    gh run rerun $run --repo NCodeGroup/identity-platform
    gh run watch $run --repo NCodeGroup/identity-platform --exit-status
    ```

    - Who: the owner.
    - Check: `gh run watch` exits 0, and the run passes. A run that fails because a service control policy denies an
      action is fixed as section 1's rollback says for such a policy: it is detached, then corrected in a pull
      request.

### Into the Root's Code

11. **The pull request,** once step 9 is done. It adds `aws_organizations_account.identity` to
    [main.tf](../live/bootstrap/main.tf), named `ncode-identity`, with its root email from a sensitive variable,
    `identity_root_email`, and the lifecycle of `aws_organizations_account.audit`; an `import` block that adopts it by
    the ID in the variable `identity_account_id` while that is set; its entry in `member_accounts`, so the apply
    assigns the administrators to it ([ADR-1012](decisions/1012-administrators-sign-in-to-every-account.md) gives
    each member account that assignment); and `TF_VAR_identity_root_email` in section 1's step 12.
    - Who: an agent, in a pull request the owner merges.
    - Check: the pull request's checks pass, and `member_accounts` lists `ncode-identity`.
12. **The apply that brings it in,** once step 11's pull request has merged: in a shell set up as section 1's step 12
    says, also give it the account's root email and ID, then plan and apply:

    ```powershell
    $env:TF_VAR_identity_root_email = Read-Host 'Root email of ncode-identity'
    $env:TF_VAR_identity_account_id = Read-Host 'Account ID of ncode-identity'
    tofu plan -out bootstrap.tfplan
    tofu apply bootstrap.tfplan
    Remove-Item bootstrap.tfplan
    Remove-Item Env:TF_VAR_identity_account_id
    Remove-Item Env:TF_VAR_identity_root_email
    ```

    Answer `<mailbox>+ncode-identity@<domain>` and `<platform account ID>`.
    - Who: the owner.
    - Check: the plan imports `aws_organizations_account.identity`, changing nothing on it but adding the root's
      `source` tag, adds the administrators' assignment to `ncode-identity`, and changes, replaces or destroys nothing
      else. After the apply, `tofu plan` reports no changes, and the AWS access portal lists `ncode-identity` with
      `AdministratorAccess`.
13. **The administrators and the bastion take over.** Sign in to `ncode-identity` through the access portal, and
    remove every principal but `arn:aws:iam::<management account ID>:root` from the trust policy of
    `OrganizationAccountAccessRole`, as step 3 writes it, so the old organization no longer reaches the account. Then
    give the bastion the account's pair of profiles and run section 1's steps 14 and 15 for it, and delete
    `<platform profile>` from the owner's AWS config.
    - Who: the owner, then the owner on the bastion.
    - Check: `aws iam get-role --role-name OrganizationAccountAccessRole --profile ncode-identity-org-access --query 'Role.AssumeRolePolicyDocument'`
      names `ncode-mgmt`'s root alone, and section 1's step 15 checks pass in `ncode-identity`.

### Rollback

- Before step 9's acceptance, cancel the invitation from `ncode-mgmt`:
  `aws organizations cancel-handshake --handshake-id <handshake ID> --profile ncode-mgmt-admin`.
  - Who: the owner.
  - Check: `aws organizations describe-handshake --handshake-id <handshake ID> --profile ncode-mgmt-admin --query 'Handshake.State'`
    prints `CANCELED`.
- After the acceptance, the rollback starts from `ncode-mgmt`, since `ncode-guardrails` denies the account leaving on
  its own. Once step 12 has applied, a pull request first drops the account from `member_accounts` and replaces its
  resource with a `removed` block whose lifecycle sets `destroy = false`, and the owner applies it as section 1's
  step 12 says: the apply removes the administrators' assignment and leaves the account as it is. Then remove the
  account from the organization, which needs the payment method and contact information of step 2, and which deletes
  the bastion's roles in it and the account's tags in the organization:

  ```powershell
  aws organizations remove-account-from-organization --account-id <platform account ID> --profile ncode-mgmt-admin
  ```

  The old organization then invites the account again, and the owner accepts as steps 8 and 9 do, with the two
  organizations' roles swapped.
  - Who: the owner.
  - Check: `aws organizations list-accounts --profile ncode-mgmt-admin --query 'Accounts[].Name'` no longer lists
    `ncode-identity`, and the old organization lists the account as active.
