# aws-cybris-net

Infrastructure as code for the `cybris.net` Amazon Web Services (AWS) account:
the account baseline, the network, and the hosts that serve public Domain Name
System (DNS), Network Time Protocol (NTP), and web services. Everything is
OpenTofu. During the adoption of the existing environment, plans and applies
run from a workstation; once every stack is adopted, continuous integration
(CI) plans every pull request and applies `main` through roles that GitHub
Actions assumes with OpenID Connect (OIDC), see "Continuous integration".

[![Validate](https://github.com/cdf-eagles/aws-cybris-net/actions/workflows/validate.yml/badge.svg)](https://github.com/cdf-eagles/aws-cybris-net/actions/workflows/validate.yml)
[![pre-commit](https://img.shields.io/badge/pre--commit-enabled-brightgreen?logo=pre-commit)](https://github.com/pre-commit/pre-commit)

## Layout

Stacks are ordered by lifecycle, not by resource type: the lower the number,
the less often it changes and the more it protects.

| Stack | Holds | State | Applied with |
|---|---|---|---|
| `stacks/00-bootstrap` | the Simple Storage Service (S3) bucket that stores every stack's state, its own included | `aws-cybris-net/00-bootstrap.tfstate` | administrator |
| `stacks/10-account` | identity (Identity and Access Management (IAM) Identity Center permission sets, OpenID Connect roles for GitHub Actions), CloudTrail, GuardDuty, Config, budgets, cost anomaly alerts, contacts, the restic backup bucket for soundwave and its IAM user | `aws-cybris-net/10-account.tfstate` | administrator |
| `stacks/20-platform` | Virtual Private Cloud (VPC), subnets, security groups, Key Management Service (KMS) key and the account's default Elastic Block Store (EBS) key setting, Elastic Internet Protocol (IP) address (EIP), data volumes, snapshot policy | `aws-cybris-net/20-platform.tfstate` | engineer |
| `stacks/30-hosts/<name>` | one instance per directory, its volume attachments, EIP association, and status-check alarm; the only stacks that are ever destroyed | `aws-cybris-net/30-hosts-<name>.tfstate` | engineer |
| `stacks/40-sites/<name>` | a public site: its S3 bucket, CloudFront distribution, AWS WAF web access control list (ACL), CloudFront flat-rate plan, and AWS Certificate Manager (ACM) certificate | `aws-cybris-net/40-sites-<name>.tfstate` | engineer |
| `modules/` | code shared by the stacks | -- | -- |

Stacks read each other's **identifiers only** through `terraform_remote_state`
outputs. No stack exports whole objects. A stack reads only lower-numbered
stacks, through their outputs or a data source, so an empty account applies in
number order ("Applying every stack from nothing").

## Rules

- **Nothing in the running environment is stopped, replaced, or deleted by an
  apply unless the change names it.** Existing resources are adopted with
  `import` blocks, and an adoption plan that shows `destroy` or `replace` is a
  failed change, not a judgment call. A change that removes something on
  purpose states its expected plan line and every resource it destroys before
  the plan runs, and is applied from its branch on a workstation before its
  pull request merges; the Plan check still refuses any destroy or replace, so
  it passes once the apply has run. The EIP, the data volumes, the KMS key,
  the VPC, the state bucket, and the `freebsd-images` bucket carry
  `prevent_destroy`.
- Every stack pins `required_version` and the AWS provider, and commits its
  `.terraform.lock.hcl`.
- Credentials come from IAM Identity Center (`aws sso login`) for people and
  from OIDC-assumed roles for CI; no access keys are stored anywhere. The
  one exception, decided 2026-10-30, is the IAM user `restic-soundwave`,
  which restic uses to back up soundwave.sleem.net to S3: an administrator
  creates its access key outside OpenTofu, so the key never reaches state,
  and keeps it in 1Password. The administrator profile is `cybris`; further
  permission sets get `cybris-<permission set>`.
- Tags: the provider's `default_tags` set `Project`, `Environment`, `Owner`,
  `ManagedBy`, `Repository`, and `Stack` on every resource; a resource adds only
  `Name` and purpose tags such as `Backup` or `Protected`.
- Comments explain an action that is not obvious. Reasoning goes in
  `CHANGELOG.md` and the commit message.

## Prerequisites

- [OpenTofu](https://opentofu.org/), [tflint](https://github.com/terraform-linters/tflint),
  and [terraform-docs](https://terraform-docs.io/) at the versions in
  `.tool-versions`, which the `tool-pins` pre-commit hook keeps equal to the
  workflow pins.
- [AWS Command Line Interface (CLI)](https://aws.amazon.com/cli/) v2 with an
  Identity Center session configured (`aws configure sso`).
- [pre-commit](https://pre-commit.com/): `pre-commit install` once per clone.
  The hooks run `tofu fmt`, `tofu validate`, tflint, Checkov, terraform-docs,
  secret scanning, and actionlint.

Installation on macOS (Homebrew), Fedora, Red Hat Enterprise Linux, Ubuntu,
and Debian is in [docs/prerequisites.md](docs/prerequisites.md).

## First-time AWS CLI setup

Access is through IAM Identity Center, which the AWS CLI still calls single
sign-on (SSO); nothing is applied with an access key. Once per workstation,
create a session and a profile:

```sh
aws configure sso
```

Answer the prompts as follows; everything else keeps its default:

| Prompt | Value |
|---|---|
| SSO session name | `cybris` |
| SSO start uniform resource locator (URL) | the Identity Center start URL of the account (`https://<alias>.awsapps.com/start`) |
| SSO region | `us-east-1` |
| SSO registration scopes | `sso:account:access` |
| account | the account ID shown on the Identity Center start page |
| role (permission set) | `AdministratorAccess` for `00-bootstrap` and `10-account`; `EngineerLead` for the other stacks |
| default client region | `us-east-1` |
| profile name | `cybris` for the administrator set, `cybris-<permission set>` for the others |

The result in `~/.aws/config` looks like this; it can also be written by hand:

```ini
[profile cybris]
region = us-east-1
sso_session = cybris
sso_account_id = <account id>
sso_role_name = AdministratorAccess

[sso-session cybris]
sso_start_url = https://<alias>.awsapps.com/start
sso_region = us-east-1
sso_registration_scopes = sso:account:access
```

One `sso-session` block serves every profile; add a `[profile cybris-<set>]`
block per permission set, differing only in `sso_role_name`. Sign in with
`aws sso login --profile cybris` (the browser opens once; the session lasts as
long as the permission set allows) and check with
`aws sts get-caller-identity --profile cybris`.

## Done by hand before an apply

Seven things are made by hand, because no stack creates them and the stacks that
need one fail without it. On an empty account they come in this order; on a
live account the checks show what is already in place. Every check only reads.
The `op.env` files of `10-account` and `30-hosts/persephone` are also made by
hand, from their `.example` files; each stack's README says what its variables
hold.

1. **An Identity Center instance and an administrator user**, both made in the
   console, in `us-east-1`. Needed before the first `aws sso login` and before
   `10-account`, whose plan reads the instance (`aws_ssoadmin_instances`) and
   the user (`admin_user_name` in `op.env`, exactly as typed on the start page)
   and stops with a data source error when either is missing. The stack
   creates the groups, the permission sets, and the user's memberships. A
   new instance has no permission set, and `10-account` is what creates
   `AdministratorAccess`, so the first sign-in comes from an
   `AdministratorAccess` set made by hand and assigned to the user, which
   `10-account`'s first apply adopts with `import` blocks; the steps are in
   `stacks/10-account/README.md`, "First administrator sign-in on an empty
   account".

   ```sh
   aws sso-admin list-instances --profile cybris --query 'Instances[].[InstanceArn,IdentityStoreId]' --output text
   ```

   The check prints one line.

2. **The AWS Marketplace subscription for the host image.**
   `30-hosts/persephone/instance.tf` launches `ami-00a1141286ec55116`, an
   Amazon Machine Image (AMI) from the Marketplace, and a launch from an
   account that has not subscribed fails with `OptInRequired` (the product is
   free). Needed before the instance is first created or replaced. In the
   console, in `us-east-1`, as the engineer role: EC2, AMIs, Public images,
   search the AMI, open its Marketplace product, and subscribe. The console's
   Manage subscriptions page lists the subscription; nothing in this
   repository reads it. The image can be checked, because a Marketplace image
   can be delisted, and then `ami` needs a new value and a new subscription:

   ```sh
   aws ec2 describe-images --image-ids ami-00a1141286ec55116 --query 'Images[].[Name,State]' --output text --profile cybris-engineer --region us-east-1
   ```

   An empty answer means the image is gone.

3. **The Amazon Elastic Compute Cloud (EC2) key pair.** `instance.tf` sets
   `key_name = var.key_pair_name`, and no resource in this repository creates
   the pair, so it exists in `us-east-1` before the instance does. Its name
   comes from `TF_VAR_key_pair_name` in `30-hosts/persephone/op.env` and is
   never committed, because the name carries an account name; the private half
   stays in 1Password. Import the public half under that name:

   ```sh
   aws ec2 import-key-pair --key-name "<key pair name>" --public-key-material fileb://<path to the public key file> --profile cybris-engineer --region us-east-1
   ```

   Check it from `stacks/30-hosts/persephone`; on a live account also check
   that the instance carries the same name, because `key_name` is not in the
   instance's `ignore_changes` and a different name plans a replacement:

   ```sh
   op run --env-file=op.env -- sh -c 'aws ec2 describe-key-pairs --key-names "$TF_VAR_key_pair_name" --query "KeyPairs[].KeyName" --output text --profile cybris-engineer --region us-east-1'
   aws ec2 describe-instances --instance-ids "$(tofu output -raw instance_id)" --query 'Reservations[].Instances[].KeyName' --output text --profile cybris-engineer --region us-east-1
   ```

   The pair is not an `aws_key_pair` resource because it is made once and
   never changed: its name is a secret value from `op.env`, its private half
   never leaves 1Password, and a resource would only record its own creation.

4. **The five Plan workflow secrets**, repository secrets set once in GitHub
   with the GitHub CLI, `gh`, run from a clone so it finds the repository.
   Needed before the first pull request: the Plan check is required, so until
   all five exist no pull request merges. `AWS_PLAN_ROLE_ARN` is the
   `gha_aws_cybris_net_plan_role_arn` output of `10-account` (an Amazon
   Resource Name (ARN) that carries the account ID, which is why it is a
   secret); the other four are the values `30-hosts/persephone/op.env`
   supplies. Piping keeps every value out of the terminal and the shell
   history:

   ```sh
   cd stacks/10-account
   tofu output -raw gha_aws_cybris_net_plan_role_arn | gh secret set AWS_PLAN_ROLE_ARN
   cd ../30-hosts/persephone
   for name in key_pair_name login_account_name login_account_uid login_account_gid; do
     upper=$(printf '%s' "$name" | tr '[:lower:]' '[:upper:]')
     op run --env-file=op.env -- sh -c "printf '%s' \"\$TF_VAR_$name\"" | gh secret set "TF_VAR_$upper"
   done
   ```

   The check lists five names and never shows a value:

   ```sh
   gh secret list
   ```

5. **The trusted repository identifiers.** The OIDC roles trust a repository by
   its subject, which carries the numeric identifiers of its owner and of the
   repository. They are `github_owner_id` and `github_repository_ids` in
   `stacks/10-account/variables.tf`. Needed before `10-account` is applied and
   before a repository's first Plan run; a repository that is re-created
   has a new identifier, and a new repository must be added to the map. The
   command prints the repository's identifier, then its owner's, and both must
   equal the values in that file:

   ```sh
   gh api 'repos/{owner}/{repo}' --jq '.id, .owner.id'
   ```

6. **The Tailscale Open Authorization (OAuth) client that enrols persephone.**
   persephone has its own client, with the scope `auth_keys` and the one tag
   `tag:enroll-cybris`, made in the Tailscale admin console. The tags it may
   apply are not a console setting: they are the tags `tag:enroll-cybris` owns
   under `tagOwners` in `policy.hujson` of the `tailscale-acl` repository,
   which `scripts/check-policy.py` there pins to `tag:virtual`,
   `tag:freebsd`, `tag:dns`, `tag:ntp`, and `tag:exitnode`. Needed before the
   host's Ansible enrols the node, which is after the apply, not before it. On
   a rebuild, remove the old node in the console first; never rename it. Check
   in the console that the client lists that scope and that one tag, and from
   a clone of `tailscale-acl`:

   ```sh
   python3 scripts/check-policy.py
   ```

7. **The SonarCloud user token and the SonarCloud role's secrets.** A token
   made in SonarCloud (My Account, Security) with an expiry, kept as the API
   Credential item `SonarCloud CI token` in 1Password's Personal vault with
   that expiry set on the item. Needed before `10-account` is planned, since
   `op.env` reads it for the write-only parameter value (see the stack
   README, "SonarCloud token for CI analyses"). After the apply, each
   repository that runs the analysis gets the role's ARN as a secret, piped
   so the value never reaches the terminal:

   ```sh
   cd stacks/10-account
   for repo in mcp-allowlist-proxy py-findbig zpool-status-exporter; do
     tofu output -raw gha_sonarcloud_scan_role_arn | gh secret set AWS_SONARCLOUD_ROLE_ARN --repo "cdf-eagles/$repo"
   done
   ```

   The check prints the secret's name and date for each repository, never its
   value:

   ```sh
   for repo in mcp-allowlist-proxy py-findbig zpool-status-exporter; do gh secret list --repo "cdf-eagles/$repo"; done
   ```

## Working a stack

```sh
aws sso login --profile cybris
export AWS_PROFILE=cybris
cd stacks/00-bootstrap
tofu init
tofu plan -out tf.plan
tofu show tf.plan        # read it: 0 to destroy, 0 to replace
tofu apply tf.plan
```

## 1Password integration

The workstation shell wraps `tofu` in [1Password CLI](https://developer.1password.com/docs/cli/)'s
`op run`, so any `op://` reference in the environment is resolved at run
time and secrets never sit in a file:

```sh
run_tofu () {
  if [ -e "op.env" ]; then
    op run --env-file=op.env -- tofu "$@"
  else
    op run -- tofu "$@"
  fi
}
alias tofu=run_tofu
```

This repository has no `op.env`: credentials are Identity Center sessions,
so `op run` passes the environment through unchanged and only `AWS_PROFILE`
matters. Export it once per shell rather than prefixing each command, because
a `VAR=value tofu ...` prefix is not reliably alias-expanded.

A stack that ever needs a secret (an application programming interface (API)
token for a provider, say) gets an `op.env` next to its code, one variable per
line, each value an `op://<vault>/<item>/<field>` reference (or
`op://<vault>/<item>/<section>/<field>` when the item has sections):

```sh
TF_VAR_provider_token = "op://<Vault Name>/<item>/credential"
```

`op.env` is ignored by git because a reference names the vault and the item;
commit an `op.env.example` with the same variables and placeholder item names
instead. `op run` resolves the references at run time and masks the values in
output, so a plan that prints one shows it redacted. The previous
repositories' `op.env` files held a static access-key pair; that pair is
retired with them and nothing here recreates it.

Every stack, `00-bootstrap` included, keeps its state in the bucket with the
native S3 lock file; no DynamoDB table is involved.

## Creating the state bucket from nothing

`00-bootstrap` stores its state in the bucket it manages, so on an account
where the bucket does not exist yet the first apply runs with a local backend
and the state is moved into the bucket afterwards. Bucket names are global:
set the name in both `variables.tf` (`state_bucket_name`) and the `backend`
block of `versions.tf` before starting.

```sh
aws sso login --profile cybris
cd stacks/00-bootstrap
mv imports.tf imports.tf.off       # nothing exists to import yet
printf 'terraform {\n  backend "local" {}\n}\n' > backend_override.tf
AWS_PROFILE=cybris tofu init
AWS_PROFILE=cybris tofu plan -out tf.plan
AWS_PROFILE=cybris tofu apply tf.plan
rm backend_override.tf
AWS_PROFILE=cybris tofu init -migrate-state
rm terraform.tfstate terraform.tfstate.backup imports.tf.off
```

`backend_override.tf` is ignored by git (`*_override.tf`) and must not be
committed. `-migrate-state` copies the local state into the bucket under the
key in `versions.tf`; the local files are then surplus.

## Applying every stack from nothing

Do the steps of "Done by hand before an apply" first. No stack reads a higher-numbered stack, through `terraform_remote_state` or a
data source, so on an empty account each stack applies whole, in number order,
with no targeted apply:

1. `00-bootstrap`, as administrator, with the local-backend procedure above;
   the administrator's first sign-in uses the hand-made set described in
   `stacks/10-account/README.md`.
2. `10-account`, as administrator (`AWS_PROFILE=cybris`), after the steps its
   README lists before a first apply. It creates the Data Lifecycle Manager
   (DLM) role and the permission sets the later stacks need.
3. `20-platform`, as engineer (`AWS_PROFILE=cybris-engineer`). It creates the
   KMS key, makes it the account's default EBS key, and passes the DLM role
   that `10-account` outputs.
4. Each `30-hosts/<name>`, as engineer, which reads `10-account` and
   `20-platform`, after the Marketplace subscription and the key pair.
5. Each `40-sites/<name>`, as engineer, which reads no other stack. A site
   served under its own name needs its certificate's validation record in
   the `cybris.net` zone before the distribution can carry the name; the
   stack's README gives the order.

A change that makes a stack read a higher-numbered one breaks this order and
is refused in review; the account default that names a `20-platform` key is
therefore set in `20-platform`, not `10-account`.

## Adopting an existing state bucket

When the bucket already exists (this account's case: it was created by an
earlier repository), nothing is created. The stack adopts the bucket and its
settings with `import` blocks, which OpenTofu evaluates during `plan` and
`apply` and which become inert once the state holds the resources. The blocks
used on 2026-10-04 were in `stacks/00-bootstrap/imports.tf`, removed after
the apply:

```hcl
import {
  to = aws_s3_bucket.state
  id = var.state_bucket_name
}

import {
  to = aws_s3_bucket_versioning.state
  id = var.state_bucket_name
}

import {
  to = aws_s3_bucket_public_access_block.state
  id = var.state_bucket_name
}

import {
  to = aws_s3_bucket_ownership_controls.state
  id = var.state_bucket_name
}

import {
  to = aws_s3_bucket_server_side_encryption_configuration.state
  id = var.state_bucket_name
}
```

Only settings the bucket already has are imported; the lifecycle rule and
the bucket policy are created because the bucket had none. A setting that
exists but is not imported would be created again and fail, and a setting
that is imported but does not exist fails the plan with "resource not found",
so read `aws s3api get-bucket-*` first and import exactly what is there.
The backend in `versions.tf` is already S3, so the first `tofu init` writes
only the new state key; the plan must then show `N to import, ... 0 to
destroy` with every change an addition or an in-place update. Any
`replace` means a declared attribute disagrees with the bucket: fix the code
to match, never the bucket to match the code.

The same pattern adopts every other existing resource in later stacks: one
`import` block per resource, a plan with no destroy and no replace, and the
blocks deleted in the commit that records the apply.

## Checks

`pre-commit run --all-files` runs the formatting, validation, lint, security,
secret, documentation, and workflow checks before a commit. The Validate
workflow runs those same checks, and also scans the history of the checked-out
commit for secrets with gitleaks (on a pull request, `main` plus the pull
request). It runs on every pull request and every push to `main`, with no path
filter, and weekly, and needs no AWS credentials. Its tools are pinned where an
updater reads them: pre-commit and shellcheck in `ci/requirements.txt`,
Checkov in `ci/checkov/requirements.txt` (its own virtual environment, since
it needs an older `packaging` than virtualenv), and the hooks in `.pre-commit-config.yaml`, both updated
by Dependabot; gitleaks and terraform-docs by version and checksum, and
OpenTofu and tflint as `TOFU_VERSION` and `TFLINT_VERSION`, in the workflows'
`env`, where the weekly run's Tool drift job opens an issue when one falls
behind its latest release. `pre-commit install` also installs a push hook that
runs gitleaks over the commits being pushed. Both gitleaks scans read
`.gitleaks.toml`: gitleaks' default rules plus an allowlist for ACM
key-algorithm names, which the default `generic-api-key` rule reports as
secrets.

The Validate workflow's Snyk job tests the Python tools pinned in
`ci/requirements.txt` and `ci/checkov/requirements.txt` and fails on any high or critical dependency issue, a
scan error, or a missing `SNYK_TOKEN` secret. The secret is set both as an
Actions secret and as a Dependabot secret, because Dependabot's pull requests
cannot read Actions secrets. The Snyk CLI is pinned with its checksum in the
workflow's `env`, and the Tool drift job tracks it. `.snyk` ignores two findings in
checkov's dependencies that no version fixes, each until an expiry date,
after which the job fails on them again; `virtualenv`, which pre-commit
brings in, is pinned in `ci/requirements.txt` at a fixed release.

The Plan workflow runs on every pull request, every push to `main`, and weekly,
reaches the account through an OpenID Connect (OIDC) role that trusts pull
requests and `main` only (so a manual run works from `main` only), and applies
nothing. The weekly run keeps one open
issue per stack, titled `AWS drift: <stack>`, while that stack's plan shows
changes, and closes it at the first clean plan.
Dependabot pull requests get no OIDC token: Plan skips a Dependabot change that
touches only `.github/` and `ci/`, and fails any other, which is then checked out on a
branch of the account's own.

## Repository settings

`scripts/configure-github.sh` applies the standard GitHub settings to one of
the account's repositories with the GitHub command-line interface (CLI),
signed in as an owner, and is safe to run again; `--show` prints the current
state without changing it. It sets: squash as the only merge method with the
branch deleted on merge; no legacy branch protection on the default branch (the ruleset replaces it, and a leftover rule applies unseen beside it); secret scanning with push protection (public
repositories only, because private ones need a paid add-on); Dependabot
alerts and security updates; private vulnerability reporting (public
repositories only, because GitHub offers it for nothing else);
Actions limited to GitHub's own actions plus the repository's listed
third-party ones, every action required to be pinned to a full commit hash
(SHA, secure hash algorithm), with a read-only default token; and a ruleset on `main`
that requires a pull request, signed commits, and linear history, and forbids
force-pushes and deletion.

The per-repository values live in `scripts/github-settings/<repository>.conf`:

| Setting | Meaning |
|---|---|
| `allowed_actions` | third-party actions allowed besides GitHub's own, space-separated |
| `required_checks` | status checks the `main` ruleset requires, one per line; empty for none |
| `bypass_deploy_keys` | `true` lets the repository's deploy keys bypass the `main` ruleset |
| `release_tags` | `true` for a repository that releases by signed tags: see below |
| `release_tag_pattern` | the tags `release_tags` protects, an fnmatch pattern under `refs/tags/`; `v*` when unset |
| `pages` | `workflow` publishes GitHub Pages from the repository's Actions workflows; `false` (the default) leaves Pages alone |

With `release_tags="true"`, the tags that `release_tag_pattern` matches may be
created only by the administrator role (`release-tags-create`) and can never
be moved or deleted by anyone (`release-tags-immutable`), so a published
release cannot change. zpool-status-exporter, mcp-allowlist-proxy, and
py-findbig protect `v*`; ansible-common protects every tag (`*`), because its
releases are named as the version with no `v` and its other tag keeps the
history of the roles it removed. A `*` does not match a slash, so a tag name
with one is not covered.

With `pages="workflow"`, GitHub Pages is enabled with the workflow build
type, and the `github-pages` environment accepts deployments only from the
default branch, so a workflow run on any other branch cannot publish the
site. packages sets it.

This repository requires the `validate` check and both `plan` checks.
`.github/dependabot.yml` keeps the pinned actions, the provider
constraints, and each stack's `.terraform.lock.hcl` current with one grouped
pull request a week, after a seven-day cooldown on new releases. The stacks use
Dependabot's `opentofu` ecosystem, which reads the `registry.opentofu.org`
entries that `tofu init` writes to a lock file, so a release that the `~> 6.0`
constraint already allows still moves the lock file. That pull request touches
`stacks/`, so Plan fails it as it fails every such Dependabot change, and the
change is checked out on a branch of the account's own.

```sh
sh scripts/configure-github.sh aws-cybris-net --show
sh scripts/configure-github.sh aws-cybris-net
```

## Continuous integration

Reached stack by stack: a stack joins CI once it is adopted and its plan is
clean from a workstation.

| Workflow | Trigger | Role | Does |
|---|---|---|---|
| Validate | every pull request | none | format, validate, tflint, Checkov |
| Plan | every pull request, every push to `main`, weekly | `gha-aws-cybris-net-plan` (ReadOnlyAccess plus state read; trusts pull requests and `main`) | `tofu plan` of `20-platform`, `30-hosts/persephone`, and `40-sites/freebsd-images`, summary line in the job summary; **fails if the plan would destroy or replace anything**; weekly, opens, updates, or closes each stack's `AWS drift` issue |
| SonarCloud analysis (in mcp-allowlist-proxy, py-findbig, and zpool-status-exporter) | pull requests of the repository's own branches, every push to `main` | `gha-sonarcloud-scan` (reads `/ci/sonarcloud/token` only; trusts pull requests and `main`) | reads the SonarCloud token and runs the analysis with test coverage |
| Apply | not yet | `gha-aws-cybris-net-apply` (the EngineerLead policy) | decided 2026-10-05: applies stay on a workstation until the rebuild of the host is done; the workflow and its role follow afterwards |

The trust policies of the OIDC roles name each repository by both subject
shapes GitHub issues, the original and the immutable one with owner and
repository IDs (`10-account`, `github_repository_ids`); a new repository
needs its ID added there before its first run.

The Plan workflow needs five repository secrets, set once by hand:
`AWS_PLAN_ROLE_ARN` (the `gha_aws_cybris_net_plan_role_arn` output of
`10-account`; it carries the account ID, which is why it is a secret), and
`TF_VAR_KEY_PAIR_NAME`, `TF_VAR_LOGIN_ACCOUNT_NAME`,
`TF_VAR_LOGIN_ACCOUNT_UID`, and `TF_VAR_LOGIN_ACCOUNT_GID` (the values the host stack's `op.env` supplies). The
job exchanges its OpenID Connect token for a session with the runner's own
AWS command line interface (CLI), so no third-party action handles
credentials. Plans take no state lock; nothing in CI writes to the bucket.

`00-bootstrap` and `10-account` are applied from a workstation, not CI:
the first owns the bucket the CI roles read state from, the second creates
those roles and holds the account's identity configuration. Their state is
in the bucket like every other stack's.

## Licenses

The files in this repository are under the [BSD 3-Clause license](LICENSE).

The repository holds only configuration and scripts and copies in no third-party code. `tofu init` downloads the HashiCorp AWS provider (Mozilla Public License 2.0) from the OpenTofu registry at the version pinned in each stack's `.terraform.lock.hcl`, and OpenTofu itself is under the Mozilla Public License 2.0; neither is part of this repository. The provider's source is at [hashicorp/terraform-provider-aws](https://github.com/hashicorp/terraform-provider-aws).
