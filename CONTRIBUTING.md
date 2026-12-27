# Contributing

Pull requests are squash merged into `main` and need signed commits.

## Rules

- **No apply stops, replaces, or deletes anything that runs unless the change
  names it.** To remove something on purpose:
  1. State the expected plan line and every resource it destroys before the plan
     runs.
  2. Apply only a matching plan, from the branch, on a workstation, before the
     pull request merges. The Plan check refuses every destroy and replace, so
     it passes only after the apply.
- To adopt an existing resource, write one `import` block per resource and
  setting that exists. Apply only a plan with no destroy and no replace; fix the
  code to match the resource, never the reverse. Delete the blocks once applied.
- Keep `prevent_destroy` on the public address, the data volumes, the Virtual
  Private Cloud (VPC), and every storage bucket.
- A stack reads only lower-numbered stacks, through outputs or a data source,
  and outputs carry identifiers, never whole objects. This lets an empty account
  apply in number order.
- Pin `required_version` and the Amazon Web Services (AWS) provider in every
  stack, and commit its `.terraform.lock.hcl`.
- Store no access key. People sign in through Identity and Access Management
  (IAM) Identity Center, and GitHub Actions assumes roles with OpenID Connect
  (OIDC). The one exception is the IAM user `restic-soundwave`: an administrator
  creates its key outside OpenTofu, so that it never reaches state, and keeps it
  in 1Password.
- The provider's `default_tags` set `Project`, `Environment`, `Owner`,
  `ManagedBy`, `Repository`, and `Stack`. A resource adds only `Name` and
  purpose tags such as `Backup` or `Protected`.
- Comments explain an action that is not obvious. Reasoning goes in
  [CHANGELOG.md](CHANGELOG.md) and the commit message.

Each stack's state is `aws-cybris-net/<stack>.tfstate` in the state bucket, with
a hyphen for each slash in the stack's name. The bucket holds the lock file too.

## Checks

```sh
pre-commit install            # once per clone
pre-commit run --all-files    # before each commit
```

`pre-commit install` also adds a push hook that scans the pushed commits for
secrets with gitleaks. `.gitleaks.toml` holds its allowlist.

## Continuous integration

Jobs of the continuous integration (CI) workflows in `.github/workflows`. Both
run on every pull request, on every push to `main`, and weekly. Neither applies
anything.

| Workflow | Job | Does |
|---|---|---|
| Validate | `validate` | The pre-commit checks, and gitleaks over the checked-out commit's history |
| Validate | Snyk | Fails on a high or critical issue in the pinned Python tools, a scan error, or a missing token |
| Validate | Tool drift | Weekly; opens an issue when a tool pinned in a workflow is behind its latest release |
| Plan | `plan (<stack>)` | Plans `20-platform`, `30-hosts/persephone`, and `40-sites/freebsd-images`; **fails on any destroy or replace** |
| Plan | Drift report | Weekly; keeps one open issue, `AWS drift: <stack>`, while a stack's plan shows changes, and closes it at the first clean plan |

- `00-bootstrap` and `10-account` are never planned in CI: they hold the bucket
  and the roles that CI depends on.
- Plan's role, `gha-aws-cybris-net-plan`, is read-only and trusts only pull
  requests and `main`, so a manual run works from `main` only. Plans take no
  state lock.
- A repository that assumes a role needs its
  [identifier added](docs/rebuild.md#done-by-hand-before-an-apply) before its
  first run.
- Dependabot gets no OIDC token. Plan skips its pull requests that touch only
  `.github/` and `ci/`, and fails every other one, provider updates included:
  check that change out on a branch of your own.
- Each finding ignored in `.snyk` has an expiry date, after which the Snyk job
  fails on it again.

### Tool versions

Dependabot opens grouped pull requests weekly, at least seven days after a
release.

| Tools | Pinned in | Updated by |
|---|---|---|
| pre-commit and shellcheck | `ci/requirements.txt` | Dependabot |
| Checkov | `ci/checkov/requirements.txt`, apart because it needs an older `packaging` | Dependabot |
| Hooks | `.pre-commit-config.yaml` | Dependabot |
| Actions | `.github/workflows` | Dependabot |
| AWS provider | Each stack's `.terraform.lock.hcl` | Dependabot |
| gitleaks, terraform-docs, and the Snyk command-line tool | The workflows' `env`, with a checksum | Hand |
| OpenTofu, tflint, and Python | The workflows' `env` | Hand |

The `tool-pins` hook fails when `.tool-versions` or a download line in
[docs/prerequisites.md](docs/prerequisites.md) differs from the
workflows' `env`.

### Package cooldown

CI installs no Python package released less than seven days ago
(`PIP_UPLOADED_PRIOR_TO` in `validate.yml`), and Dependabot's version updates wait the
same seven days.

Its security updates do not wait, so CI fails on one for a Python package until
the release is seven days old. To merge it sooner, push a commit to its branch
that sets `PIP_UPLOADED_PRIOR_TO` to `P0D` in `validate.yml`, and restore `P7D`
once the release is seven days old.

### Secrets

| Secret | Value |
|---|---|
| `SNYK_TOKEN` | Set as both an Actions and a Dependabot secret, because Dependabot's pull requests cannot read Actions secrets |
| `AWS_PLAN_ROLE_ARN` | The `gha_aws_cybris_net_plan_role_arn` output of `10-account`, an Amazon Resource Name (ARN); secret because it carries the account ID |
| `TF_VAR_KEY_PAIR_NAME`, `TF_VAR_LOGIN_ACCOUNT_NAME`, `TF_VAR_LOGIN_ACCOUNT_UID`, and `TF_VAR_LOGIN_ACCOUNT_GID` | The values in `30-hosts/persephone/op.env` |

[docs/rebuild.md](docs/rebuild.md#done-by-hand-before-an-apply) has the commands
that set the last five.
