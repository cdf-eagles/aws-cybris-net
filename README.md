# aws-cybris-net

[![Validate](https://github.com/cdf-eagles/aws-cybris-net/actions/workflows/validate.yml/badge.svg)](https://github.com/cdf-eagles/aws-cybris-net/actions/workflows/validate.yml)
[![Plan](https://github.com/cdf-eagles/aws-cybris-net/actions/workflows/plan.yml/badge.svg)](https://github.com/cdf-eagles/aws-cybris-net/actions/workflows/plan.yml)
[![Quality Gate Status](https://sonarcloud.io/api/project_badges/measure?project=cdf-eagles_aws-cybris-net&metric=alert_status)](https://sonarcloud.io/summary/new_code?id=cdf-eagles_aws-cybris-net)
[![pre-commit](https://img.shields.io/badge/pre--commit-enabled-brightgreen?logo=pre-commit)](https://github.com/pre-commit/pre-commit)
[![License](https://img.shields.io/github/license/cdf-eagles/aws-cybris-net)](LICENSE)

OpenTofu code for the `cybris.net` Amazon Web Services (AWS) account: the
account baseline, the network, a public download site, and the host that serves
public Domain Name System (DNS), Network Time Protocol (NTP), and web services.

## Stacks

The lower the number, the less often a stack changes and the more it protects.

| Stack | Holds | Profile |
|---|---|---|
| [`00-bootstrap`](stacks/00-bootstrap/README.md) | The Simple Storage Service (S3) bucket for every stack's state | `cybris` |
| [`10-account`](stacks/10-account/README.md) | Identity, roles for GitHub Actions, audit, budgets, alerts, and the restic backup bucket | `cybris` |
| [`20-platform`](stacks/20-platform/README.md) | Network, security groups, public address, data volumes, and snapshots | `cybris-engineer` |
| [`30-hosts/persephone`](stacks/30-hosts/persephone/README.md) | The instance, its attachments, and its alarm | `cybris-engineer` |
| [`40-sites/freebsd-images`](stacks/40-sites/freebsd-images/README.md) | The download site: bucket, CloudFront distribution, and certificate | `cybris-engineer` |

## Never destroy

**No apply stops, replaces, or deletes anything that runs unless the change
names it.** Read every plan before applying it. The
[rules](CONTRIBUTING.md#rules) say how to remove something on purpose.

## Work on a stack

Install the [tools](docs/prerequisites.md) and set up the
[profiles and the `tofu` wrapper](docs/setup.md) first. Every apply runs from a
workstation; continuous integration (CI) only plans.

`10-account` and `30-hosts/persephone` also need an `op.env`, made by hand from
the `op.env.example` beside it: see [secrets](docs/setup.md#secrets-in-openv).

```sh
export AWS_PROFILE=cybris    # the stack's profile, from the table
aws sso login
cd stacks/00-bootstrap
tofu init
tofu plan -out tf.plan
tofu show tf.plan            # read it: 0 to destroy, 0 to replace
tofu apply tf.plan
```

## Documentation

- [Prerequisites](docs/prerequisites.md): install the tools
- [Setup](docs/setup.md): AWS profiles and 1Password
- [Rebuild](docs/rebuild.md): what is made by hand, and applying every stack to
  an empty account
- [GitHub settings](docs/github-settings.md): the script that configures the
  account's repositories
- [Contributing](CONTRIBUTING.md): rules, checks, and CI
- [Changelog](CHANGELOG.md)

## Licenses

The files in this repository are under the [BSD 3-Clause license](LICENSE).

The repository contains no third-party code. `tofu init` downloads the HashiCorp AWS provider ([source](https://github.com/hashicorp/terraform-provider-aws), Mozilla Public License 2.0) from the OpenTofu registry, at the version in each stack's `.terraform.lock.hcl`. OpenTofu itself is under the Mozilla Public License 2.0. Neither is part of this repository.
