# Setup

Sign-in and secrets on a workstation, after the
[tools are installed](prerequisites.md).

## AWS profiles

People sign in to Amazon Web Services (AWS) through Identity and Access
Management (IAM) Identity Center, which the AWS command-line interface (CLI)
calls single sign-on (SSO). Never use an access key.

Run this once per profile:

```sh
aws configure sso
```

| Prompt | Value |
|---|---|
| SSO session name | `cybris` |
| SSO start uniform resource locator (URL) | `https://<alias>.awsapps.com/start` |
| SSO region | `us-east-1` |
| SSO registration scopes | `sso:account:access` |
| Account | The account ID shown on the start page |
| Role (permission set) | From the table below |
| Default client region | `us-east-1` |
| Profile name | From the table below |

Keep the default for every other prompt.

| Profile | Permission set | Stacks |
|---|---|---|
| `cybris` | `AdministratorAccess` | `00-bootstrap` and `10-account` |
| `cybris-engineer` | `EngineerLead` | All others |

Or write `~/.aws/config` by hand. One `sso-session` block serves every profile:

```ini
[profile cybris]
region = us-east-1
sso_session = cybris
sso_account_id = <account id>
sso_role_name = AdministratorAccess

[profile cybris-engineer]
region = us-east-1
sso_session = cybris
sso_account_id = <account id>
sso_role_name = EngineerLead

[sso-session cybris]
sso_start_url = https://<alias>.awsapps.com/start
sso_region = us-east-1
sso_registration_scopes = sso:account:access
```

Sign in and check:

```sh
aws sso login --profile cybris
aws sts get-caller-identity --profile cybris
```

## 1Password wrapper

Wrap `tofu` in the
[1Password CLI](https://developer.1password.com/docs/cli/), which resolves
`op://` references at run time and masks their values in the output. Add this to
the shell's startup file:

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

Export `AWS_PROFILE` once per shell. A `VAR=value tofu ...` prefix does not
reliably expand the alias.

## Secrets in op.env

`10-account` and `30-hosts/persephone` read secret variables from an `op.env`
beside their code. Copy `op.env.example` to `op.env` and replace each
placeholder with the item's reference:

```sh
TF_VAR_<name> = "op://<vault>/<item>/<field>"
```

For an item with sections, use `op://<vault>/<item>/<section>/<field>`.

Git ignores `op.env`, because a reference names the vault and the item. When a
stack gains a secret, commit its variable to `op.env.example` with placeholders.
