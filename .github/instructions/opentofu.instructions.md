---
applyTo: "**/*.tf,**/*.tftest.hcl,**/*.tfvars"
description: "landing-zone OpenTofu rules — the public repository's guardrails, roots, encryption, versions, local checks and when an agent may touch live infrastructure."
---

# OpenTofu Rules

The landing zone's code is OpenTofu in a public repository, so it keeps the guardrails
[Identity ADR-1132](https://github.com/NCodeGroup/Identity/blob/main/docs/decisions/1132-platform-infrastructure-code-is-public-on-github-and-its-state-and-backups-live-in-aws.md)
sets for public infrastructure code. Where a rule here has no example in this repository yet, imitate
[`NCodeGroup/identity-platform`](https://github.com/NCodeGroup/identity-platform)'s OpenTofu conventions.

## Guardrails for a Public Repository

- Never commit a credential, state, a plan, or plan or apply output: `.gitignore` keeps them out, the `gitleaks`
  pre-commit hook and GitHub's push protection catch a secret, and a secret value is marked `sensitive = true`.
- Untrusted code never runs with credentials: no workflow gives a secret or a cloud role to a fork's pull request, and
  none uses `pull_request_target` to check out a pull request's code. The `validate` workflow holds no credential and
  never plans against a backend.
- A plan is never posted to a pull request or printed to a public log, and it is uploaded as an artifact only encrypted,
  by a root's pipeline, for its apply to use
  ([ADR-1016](../../docs/decisions/1016-bootstrap-is-applied-by-hand-and-everything-else-by-a-pipeline.md) decision 7).
- Operator-specific values, such as an administrator's IP addresses, contacts, account IDs and root emails, stay out of
  the code and its text: a root reads them from the environment or a secret store when it runs.

## Agents Touch Live Infrastructure Only When the Owner Asks

A root is either bootstrap, applied from a shell with the owner's sign-in, or applied by a pipeline of its own
([ADR-1016](../../docs/decisions/1016-bootstrap-is-applied-by-hand-and-everything-else-by-a-pipeline.md)). Never approve
a pipeline's run, whoever's login the session uses. Run a bootstrap apply only when the owner asks for that apply in
this session, has signed in for it, and has seen what its plan changes; no issue, plan file, comment or earlier session
stands in for that. Otherwise the rest of this section holds.

Check a root locally with `tofu fmt`, `tofu init -backend=false`, `tofu validate`, `tofu test` with mocked providers,
`tofu providers lock` and `terraform-docs`, and nothing else. Never run `tofu plan`, `apply`, `destroy`, `import`,
`refresh`, `state`, `taint` or `force-unlock`, or `tofu init` against a backend: those need the owner's credentials and
act on live state.

A `tofu` command outside that list can call AWS even when it changes nothing. `tofu providers schema` and `tofu console`
load a root's `encryption` block, which `tofu init -backend=false`, `tofu validate` and `tofu test` leave unloaded, and
in `live/bootstrap` that block's `aws_kms` key provider assumes a role in the audit account with whatever AWS
credentials the machine holds. To read a provider's schema, run `tofu init` and `tofu providers schema -json` in a new
folder outside the repository whose one `.tf` file declares only that provider, with `AWS_CONFIG_FILE` and
`AWS_SHARED_CREDENTIALS_FILE` pointed at an empty file.

## Roots

- Each root lives in `live/<root>/`: `versions.tf` holds the `terraform` block, then `providers.tf`, `variables.tf`,
  `main.tf`, `outputs.tf`, `tests/<root>.tftest.hcl` and `README.md`.
- Its `terraform` block has an `encryption` block whose `state` and `plan` blocks each set `enforced = true`, so
  OpenTofu refuses to write either unencrypted; `validate` fails a root without them.
- `required_version = "~> <minor>"` matches `.opentofu-version`, provider constraints use `~>`, and the committed
  `.terraform.lock.hcl` pins every provider with checksums for every platform.
- Providers take their credentials from the environment only, and a comment says which variable supplies them.
- Tests use `mock_provider` for every provider and `command = plan`.
- A root's tests leave each variable that gates an `import` block unset, or set it only in a run that expects that
  variable's validation to fail, which stops before the import: `tofu test` with `mock_provider` panics on an
  `import` block it plans ("Importing is not supported in testing context"). `tofu test` also skips every run after
  the first one that fails, so a check that a test fails when a rule is loosened loosens one rule at a time.
- Every root's `README.md` ends with the section between `BEGIN_TF_DOCS` and `END_TF_DOCS`, which terraform-docs
  generates and `validate` checks: regenerate it, never edit it by hand.

## Versions

`.opentofu-version`, `.terraform-docs-version` and `.trivy-version` pin the tools, and `tenv tofu install` installs the
OpenTofu version `.opentofu-version` names. Dependabot moves the `gitleaks` hook's `rev` in `.pre-commit-config.yaml`
and, through its `opentofu` entry, the providers of each root under `live/`: their constraints in `versions.tf` and
their pins and checksums in `.terraform.lock.hcl`. The weekly `tool-pins` workflow reports a tool pin that is behind
its upstream release. When raising a pin or a provider by hand, take the newest upstream release that is at least
three days old, the cooldown that ADR-0009 in `docs/decisions/project-template/` sets for every new version.

## Local Checks

The build and test commands in `AGENTS.md` run the format check and two of the tests of `build/`, `tofu-strict` and
`tool-pins`; the `validate` workflow runs these too, and it alone runs the other `build/tests/*.tests.ps1` scripts. A
plan whose change touches the encryption check, a root's settings or the Trivy installer also runs the matching script
(`encryption-enforced`, `bootstrap-root`, `registrar-root` or `install-trivy`). Run the same before a pull request:

```powershell
tofu fmt -check -recursive

# Each root under live/; OpenTofu exits 0 on a warning, and build/tofu-strict.ps1 fails on one.
./build/tofu-strict.ps1 -chdir=live/<root> init -backend=false -lockfile=readonly
./build/tofu-strict.ps1 -chdir=live/<root> validate
./build/tofu-strict.ps1 -chdir=live/<root> test

# The generated README sections are current.
terraform-docs --config .terraform-docs.yml --recursive --recursive-path live --recursive-include-main=false --output-check .

# The Configuration scan check: every finding fails it, unless a #trivy:ignore:<ID> line below a comment that says
# why suppresses it. build/Install-Trivy.ps1 installs the Trivy .trivy-version pins and prints its path.
$trivy = ./build/Install-Trivy.ps1
& $trivy config --skip-check-update --tf-exclude-downloaded-modules --misconfig-scanners terraform --exit-code 1 .
```

`build/Install-Trivy.ps1` installs Trivy on a development machine, as the `validate` workflow's `Install Trivy` step
does with it: it downloads the release `.trivy-version` pins for the machine's platform, checks the archive against the
release's checksums file, puts `trivy` in `trivy/<version>` under the user's local application data folder, such as
`~/.local/share/trivy/<version>` on Linux, and prints the binary's path, adding nothing to `PATH`. Once that version is
there, it downloads nothing. A plan whose Done-when runs the scan lists `./build/Install-Trivy.ps1` as a setup step
under Context for the executor, and its Done-when runs the block's last two lines as one command, with
`if ($LASTEXITCODE) { exit 1 };` after the first and `; exit $LASTEXITCODE` after the second. Where the script fails,
as on a platform Trivy publishes no archive for, the scan runs only in that workflow's Configuration scan job: a plan
then leaves `trivy config` out of its Done-when commands and names the job in its Review checklist, and a finding the
job reports is fixed, or suppressed as the comment in the block above says.
