# Prerequisites

Install the tools that plan, apply, and check this repository, then
[set up the profiles](setup.md).

| Tool | Used for |
|---|---|
| [OpenTofu](https://opentofu.org/) | Plan and apply |
| [Command-line interface (CLI) v2](https://aws.amazon.com/cli/) of Amazon Web Services (AWS) | Sign-in and checks |
| [1Password CLI](https://developer.1password.com/docs/cli/) (`op`) | The [`tofu` wrapper](setup.md#1password-wrapper) |
| [pre-commit](https://pre-commit.com/) | Runs every check before a commit |
| [tflint](https://github.com/terraform-linters/tflint) | Lint |
| [Checkov](https://www.checkov.io/) | Security checks |
| [terraform-docs](https://terraform-docs.io/) | The tables in each stack's `README.md` |
| [actionlint](https://github.com/rhysd/actionlint) | Workflow lint |
| Python 3 with `pipx` | Installs pre-commit and Checkov on Linux |

`.tool-versions` pins OpenTofu, tflint, and terraform-docs. On any system,
`mise install` in the repository root installs those versions with
[mise](https://mise.jdx.dev/). A package manager may install newer ones.

## macOS

```sh
brew install opentofu awscli pre-commit checkov terraform-docs actionlint pipx
brew install terraform-linters/tap/tflint
brew install --cask 1password-cli
```

## Fedora and Red Hat Enterprise Linux (RHEL)

```sh
# OpenTofu (adds the packages.opentofu.org repository)
curl --proto '=https' --tlsv1.2 -fsSL https://get.opentofu.org/install-opentofu.sh -o install-opentofu.sh
chmod +x install-opentofu.sh
./install-opentofu.sh --install-method rpm
rm install-opentofu.sh

# AWS CLI v2: Fedora
sudo dnf install -y awscli2 pipx unzip
# AWS CLI v2: RHEL (no package; official archive)
sudo dnf install -y pipx unzip
curl -fsSL "https://awscli.amazonaws.com/awscli-exe-linux-x86_64.zip" -o awscliv2.zip
unzip -q awscliv2.zip && sudo ./aws/install && rm -rf aws awscliv2.zip
```

Add the 1Password repository with the
[Red Hat Package Manager (RPM) steps](https://developer.1password.com/docs/cli/get-started/),
then run `sudo dnf install 1password-cli`. Continue with
[every Linux system](#every-linux-system).

## Ubuntu and Debian

```sh
sudo apt-get update && sudo apt-get install -y pipx unzip curl

# OpenTofu (adds the packages.opentofu.org repository)
curl --proto '=https' --tlsv1.2 -fsSL https://get.opentofu.org/install-opentofu.sh -o install-opentofu.sh
chmod +x install-opentofu.sh
./install-opentofu.sh --install-method deb
rm install-opentofu.sh

# AWS CLI v2 from the official archive (the apt package lags)
curl -fsSL "https://awscli.amazonaws.com/awscli-exe-linux-x86_64.zip" -o awscliv2.zip
unzip -q awscliv2.zip && sudo ./aws/install && rm -rf aws awscliv2.zip
```

Add the 1Password repository with the
[Debian and Ubuntu steps](https://developer.1password.com/docs/cli/get-started/),
then run `sudo apt-get install 1password-cli`.

## Every Linux system

```sh
# pre-commit and Checkov, isolated from the system Python
pipx install pre-commit
pipx install checkov

# tflint and terraform-docs (the versions in .tool-versions), actionlint: release binaries into /usr/local/bin
curl -fsSLO https://github.com/terraform-linters/tflint/releases/download/v0.66.0/tflint_linux_amd64.zip
curl -fsSLO https://github.com/terraform-linters/tflint/releases/download/v0.66.0/checksums.txt
sha256sum --ignore-missing -c checksums.txt
unzip -q tflint_linux_amd64.zip && sudo install -m 0755 tflint /usr/local/bin/tflint && rm tflint tflint_linux_amd64.zip checksums.txt
curl -fsSL https://github.com/terraform-docs/terraform-docs/releases/download/v0.25.1/terraform-docs-v0.25.1-linux-amd64.tar.gz | tar -xz terraform-docs
sudo install -m 0755 terraform-docs /usr/local/bin/terraform-docs && rm terraform-docs
curl -fsSL https://raw.githubusercontent.com/rhysd/actionlint/main/scripts/download-actionlint.bash | bash
sudo install -m 0755 actionlint /usr/local/bin/actionlint && rm actionlint
```

On an arm64 machine, replace `amd64` with `arm64` and `x86_64` with `aarch64` in
the archive names, here and above.

## After installing, on every system

```sh
cd /path/to/aws-cybris-net
pre-commit install
tflint --init --config /path/to/aws-cybris-net/.tflint.hcl
pre-commit run --all-files
```

`tflint --init` installs the AWS ruleset once per workstation; without it the
`tofu_tflint` hook fails. `pre-commit run --all-files` must pass before the first
commit.
