# Rebuild

What no stack creates, and how to apply every stack to an empty Amazon Web
Services (AWS) account. [Set up the profiles and the `tofu`
wrapper](setup.md) first.

## Done by hand before an apply

A stack that needs one of these fails without it. On an empty account, make them
in this order. On a live account, the checks show what exists; every check only
reads.

Also make the [`op.env`](setup.md#secrets-in-openv) of `10-account` and of
`30-hosts/persephone`.

1. **An Identity Center instance and an administrator user**, in the console, in
   `us-east-1`.

   - Needed before the first `aws sso login` and before `10-account`, whose plan
     stops with a data source error when either is missing.
   - `admin_user_name` in `op.env` must equal the user name exactly as typed on
     the start page.
   - A new instance has no permission set. Make the first one by hand:
     [First administrator sign-in on an empty account](../stacks/10-account/README.md#first-administrator-sign-in-on-an-empty-account).

   The check prints one line:

   ```sh
   aws sso-admin list-instances --profile cybris --query 'Instances[].[InstanceArn,IdentityStoreId]' --output text
   ```

2. **The AWS Marketplace subscription for the host image**, an Amazon Machine
   Image (AMI). It is free.

   - Needed before the instance is first created or replaced; without it the
     launch fails with `OptInRequired`.
   - In the console, in `us-east-1`, as the engineer role: Elastic Compute Cloud
     (EC2), AMIs, Public images, search for `ami-00a1141286ec55116`, open its
     Marketplace product, and subscribe. The Manage subscriptions page lists the
     subscription.

   Check that the image still exists:

   ```sh
   aws ec2 describe-images --image-ids ami-00a1141286ec55116 --query 'Images[].[Name,State]' --output text --profile cybris-engineer --region us-east-1
   ```

   An empty answer means that it is gone: set a new `ami` in
   `stacks/30-hosts/persephone/instance.tf` and subscribe to that image.

3. **The EC2 key pair**, in `us-east-1`.

   - Needed before the instance.
   - Its name is `TF_VAR_key_pair_name` in `30-hosts/persephone/op.env`. Never
     commit the name: it carries an account name.
   - The private half stays in 1Password. Import the public half:

   ```sh
   aws ec2 import-key-pair --key-name "<key pair name>" --public-key-material fileb://<path to the public key file> --profile cybris-engineer --region us-east-1
   ```

   Check it from `stacks/30-hosts/persephone`:

   ```sh
   op run --env-file=op.env -- sh -c 'aws ec2 describe-key-pairs --key-names "$TF_VAR_key_pair_name" --query "KeyPairs[].KeyName" --output text --profile cybris-engineer --region us-east-1'
   ```

   On a live account, the instance must carry the same name. **A different name
   plans a replacement of the instance:**

   ```sh
   aws ec2 describe-instances --instance-ids "$(tofu output -raw instance_id)" --query 'Reservations[].Instances[].KeyName' --output text --profile cybris-engineer --region us-east-1
   ```

4. **The five secrets of the Plan workflow**, set with the GitHub command-line
   tool, `gh`, from a clone.

   - Needed before the first pull request: no pull request merges until all five
     exist.
   - Needs the `10-account` output and `30-hosts/persephone/op.env`. The pipes
     keep every value out of the terminal and the shell history.

   ```sh
   cd stacks/10-account
   tofu output -raw gha_aws_cybris_net_plan_role_arn | gh secret set AWS_PLAN_ROLE_ARN
   cd ../30-hosts/persephone
   for name in key_pair_name login_account_name login_account_uid login_account_gid; do
     upper=$(printf '%s' "$name" | tr '[:lower:]' '[:upper:]')
     op run --env-file=op.env -- sh -c "printf '%s' \"\$TF_VAR_$name\"" | gh secret set "TF_VAR_$upper"
   done
   ```

   The check lists the [five names](../CONTRIBUTING.md#secrets), never a value:

   ```sh
   gh secret list
   ```

5. **The trusted repository identifiers**, `github_owner_id` and
   `github_repository_ids` in `stacks/10-account/variables.tf`.

   - Needed before `10-account` is applied and before a repository's first run
     that assumes a role.
   - Add each new repository. A repository that is created again has a new
     identifier.

   From a clone of the repository, the check prints the repository's identifier,
   then its owner's. Both must equal the values in that file:

   ```sh
   gh api 'repos/{owner}/{repo}' --jq '.id, .owner.id'
   ```

6. **The Tailscale Open Authorization (OAuth) client that enrolls persephone**,
   in the Tailscale admin console, with the scope `auth_keys` and the one tag
   `tag:enroll-cybris`.

   - Needed after the apply, before the host's Ansible enrolls the node.
   - On a rebuild, remove the old node in the console first. Never rename it.
   - The tags that the client may apply are those `tag:enroll-cybris` owns under
     `tagOwners` in `policy.hujson` of the `tailscale-acl` repository.

   Check the scope and the tag in the console, and the owned tags from a clone of
   `tailscale-acl`:

   ```sh
   python3 scripts/check-policy.py
   ```

7. **The SonarCloud user token and its role's secrets.**

   - Needed before `10-account` is planned: make the token in SonarCloud (My
     Account, Security) with an expiry, and keep it in 1Password as
     [SonarCloud token for continuous integration (CI) analyses](../stacks/10-account/README.md#sonarcloud-token-for-ci-analyses)
     describes.
   - After the apply, give each repository that runs the analysis the role's
     Amazon Resource Name (ARN):

   ```sh
   cd stacks/10-account
   for repo in mcp-allowlist-proxy py-findbig zpool-status-exporter; do
     tofu output -raw gha_sonarcloud_scan_role_arn | gh secret set AWS_SONARCLOUD_ROLE_ARN --repo "cdf-eagles/$repo"
   done
   ```

   The check prints each secret's name and date, never its value:

   ```sh
   for repo in mcp-allowlist-proxy py-findbig zpool-status-exporter; do gh secret list --repo "cdf-eagles/$repo"; done
   ```

## Creating the state bucket from nothing

`00-bootstrap` keeps its state in the bucket that it creates, so the first apply
uses a local backend and then moves the state.

Bucket names are global. First set the name in both `variables.tf`
(`state_bucket_name`) and the `backend` block of `versions.tf`.

```sh
aws sso login --profile cybris
cd stacks/00-bootstrap
printf 'terraform {\n  backend "local" {}\n}\n' > backend_override.tf
AWS_PROFILE=cybris tofu init
AWS_PROFILE=cybris tofu plan -out tf.plan
AWS_PROFILE=cybris tofu apply tf.plan
rm backend_override.tf
AWS_PROFILE=cybris tofu init -migrate-state
rm terraform.tfstate terraform.tfstate.backup
```

Never commit `backend_override.tf`; git ignores it. Delete the local state files
only after `-migrate-state` has copied the state into the bucket.

## Applying every stack from nothing

Do "Done by hand before an apply" first. Apply each stack whole, in this order:

1. `00-bootstrap`, as administrator (`AWS_PROFILE=cybris`), with the procedure
   above. The first sign-in uses the
   [permission set made by hand](../stacks/10-account/README.md#first-administrator-sign-in-on-an-empty-account).
2. `10-account`, as administrator, after the steps that
   [its README](../stacks/10-account/README.md) lists before a first apply. It
   creates the permission sets and the snapshot role that later stacks need.
3. `20-platform`, as engineer (`AWS_PROFILE=cybris-engineer`).
4. Each `30-hosts/<name>`, as engineer, after the Marketplace subscription and
   the key pair.
5. Each `40-sites/<name>`, as engineer. A site under its own name needs its
   certificate's validation record in the `cybris.net` zone before the rest of
   the stack applies. This is the one targeted apply:
   [its README](../stacks/40-sites/freebsd-images/README.md) gives the order.
