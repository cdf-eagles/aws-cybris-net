# 10-account

The account's identity, audit, and alerting baseline.

- **Apply with:** the administrator profile, from a workstation, never from
  continuous integration (CI)
- **State:** `aws-cybris-net/10-account.tfstate`

| Area | What it holds |
|---|---|
| People | Identity and Access Management (IAM) Identity Center groups, permission sets, and assignments; the password policy |
| GitHub Actions | the OpenID Connect (OIDC) provider and the roles that workflows assume |
| Service roles | `dlm-snapshots` for the Data Lifecycle Manager (DLM) policy in `20-platform`; the `ec2-persephone` role and profile for `30-hosts/persephone` |
| Session Manager | transcripts to the logs bucket under `session-manager/`; the session stream encrypted with `alias/session-manager` |
| Audit | CloudTrail, GuardDuty, Amazon Web Services (AWS) Config, and IAM Access Analyzer |
| Alerts | the `account-alerts` Simple Notification Service (SNS) topic, budgets, Cost Anomaly Detection, and alternate contacts |
| Storage | Elastic Block Store (EBS) encryption by default (`20-platform` sets the key); the restic backup bucket and its IAM user |
| Secrets | the SonarCloud token in Systems Manager Parameter Store |

Not managed here: the Config rules and the Savings Plan, both made by hand.

## Permission sets

| Set | Group | Managed policy | Added to the guard rails | Session |
|---|---|---|---|---|
| AdministratorAccess | administrators | AdministratorAccess | nothing | 1 h |
| EngineerLead | engineers | PowerUserAccess | the `EngineerLead` policy: role reads, `PassRole` on `ec2-*` and `dlm-snapshots`, no state-version deletion, no Identity Center writes | 8 h |
| ReadOnly | read-only | ReadOnlyAccess | no decryption of the SonarCloud token; reading CloudFront flat-rate plans | 8 h |
| BillingAccess | billing | job-function/Billing | Cost Anomaly Detection read, create, and update, but no delete | 4 h |

The guard rails are one inline policy on every set. They allow the two `signin`
actions that the AWS Model Context Protocol (MCP) connector needs, and deny:

- requests outside `us-east-1`, `us-east-2`, and `us-west-2`, except to global
  services
- stopping or deleting CloudTrail, GuardDuty, or Config, and deleting Access
  Analyzer
- terminating, deleting, or releasing instances, volumes, addresses, and Virtual
  Private Clouds (VPCs) tagged `Protected = true`, and deleting or disabling Key
  Management Service (KMS) keys with that tag
- deleting the state, log, and restic backup buckets
- leaving the organization or closing the account

An administrator who needs one of those actions edits this stack first.

## Secrets and personal data

Copy `op.env.example` to `op.env`, which git ignores, and fill in the 1Password
references: the administrator's Identity Center user name, the alert address,
the alternate contacts' name, title, and phone number, and the SonarCloud token.
None of them appears in code or outputs.

## First administrator sign-in on an empty account

A new Identity Center instance has no permission set, and this stack creates
`AdministratorAccess`. Make that set by hand for the first sign-in; the first
apply adopts it. Do not use the root user, which would need access keys.

1. **Make the set** in the console, in `us-east-1`, after the instance and the
   administrator user exist:
   - IAM Identity Center, Permission sets, Create permission set, Predefined
     permission set, `AdministratorAccess`.
   - Name: exactly `AdministratorAccess`; another name makes the plan replace
     the set. Description: `Administrator Access`. Session duration: 1 hour.
   - AWS accounts, select the account, Assign users or groups, Users, the
     administrator user, the set. The groups do not exist yet.

2. **Sign in** with the [`cybris` profile](../../docs/setup.md#aws-profiles) and
   apply `00-bootstrap`
   ([steps](../../docs/rebuild.md#creating-the-state-bucket-from-nothing)).

3. **Create `imports.tf` here** before this stack's first plan:

   ```hcl
   # First apply on an empty account only; delete after the apply.
   data "aws_ssoadmin_permission_set" "hand_made_administrator" {
     instance_arn = local.sso_instance_arn
     name         = "AdministratorAccess"
   }

   import {
     to = aws_ssoadmin_permission_set.administrator
     id = "${data.aws_ssoadmin_permission_set.hand_made_administrator.arn},${local.sso_instance_arn}"
   }

   import {
     to = aws_ssoadmin_managed_policy_attachment.this["administrator"]
     id = "${local.managed_policies.administrator},${data.aws_ssoadmin_permission_set.hand_made_administrator.arn},${local.sso_instance_arn}"
   }
   ```

4. **Do the [first apply](#first-apply-on-an-empty-account).**

5. **Remove the hand-made assignment** of the set to the user; the
   `administrators` group now holds the set.

   ```sh
   instance=$(aws sso-admin list-instances --query 'Instances[0].InstanceArn' --output text)
   account=$(aws sts get-caller-identity --query Account --output text)
   set=$(tofu state show -no-color aws_ssoadmin_permission_set.administrator | awk '$1 == "arn" {gsub(/"/, "", $3); print $3}')
   aws sso-admin list-account-assignments --instance-arn "$instance" --account-id "$account" --permission-set-arn "$set" --query 'AccountAssignments[].PrincipalType' --output text
   user=$(aws sso-admin list-account-assignments --instance-arn "$instance" --account-id "$account" --permission-set-arn "$set" --query "AccountAssignments[?PrincipalType=='USER'].PrincipalId" --output text)
   aws sso-admin delete-account-assignment --instance-arn "$instance" --target-id "$account" --target-type AWS_ACCOUNT --permission-set-arn "$set" --principal-type USER --principal-id "$user"
   ```

   The listing shows `GROUP` and `USER` before the delete, and `GROUP` alone
   when run again. After a fresh `aws sso login --profile cybris`,
   `aws sts get-caller-identity --profile cybris` still answers.

6. **Delete `imports.tf`** in the commit that records the apply.

## First apply on an empty account

Run every command from this directory with `AWS_PROFILE=cybris` exported,
`op.env` in place, and `tofu` as the
[1Password wrapper](../../docs/setup.md#1password-wrapper).

1. **Delete the default VPCs** in every region first; the guard rails block the
   other regions afterwards. The script leaves any VPC that has a network
   interface.

   ```sh
   sh ../../scripts/delete-default-vpcs.sh            # list
   sh ../../scripts/delete-default-vpcs.sh --apply    # delete
   ```

2. **Plan and read it.** Expect `2 to import` (the hand-made set and its policy
   attachment), additions for the rest, and **0 to destroy, 0 to replace**. The
   set may take an in-place update. If the plan replaces the set, its name
   differs: rename it in the console, never in the code.

   ```sh
   tofu init
   tofu plan -out tf.plan
   tofu show tf.plan
   ```

3. **Apply**, confirm the SNS subscription from the mail it sends, sign out and
   in again so the new session length applies, and check:

   ```sh
   tofu apply tf.plan
   aws sso logout && aws sso login --profile cybris
   aws cloudtrail get-trail-status --name account --query IsLogging
   aws guardduty list-detectors
   aws guardduty list-detectors --region us-east-2
   aws guardduty list-detectors --region us-west-2
   aws accessanalyzer list-analyzers --query 'analyzers[].status'
   aws sns list-subscriptions-by-topic --topic-arn "$(tofu output -raw account_alerts_topic_arn)" --query 'Subscriptions[].SubscriptionArn'
   ```

## Cost alerts

All of them mail `alert_email`.

| Alert | Fires when |
|---|---|
| `Cybris.Net Budget` | the month's cost passes 85 or 100 percent of `budget_limit_usd`, or is forecast to pass 100 percent |
| `Restic backups (soundwave)` | costs tagged `Backup = soundwave-restic` pass $2 a month, actual or forecast |
| `Savings Plans utilization` | a day's utilization falls below 80 percent |
| Cost Anomaly Detection | an anomaly reaches at least $5 **and** at least 20 percent |

The Savings Plan is a 1-year, no-upfront Amazon Elastic Compute Cloud (EC2)
Instance Savings Plan for the `t3a` family in `us-east-1`, sized to persephone's
`t3a.medium`. Its alert fires when persephone stops for several hours or leaves
that family, up to 48 hours late.

## Restic backups of soundwave

`cybris-soundwave-restic` is private, versioned, and encrypted with keys managed by
Simple Storage Service (S3). Restic prunes its own repository, so current
objects never expire. Deleted and overwritten objects stay recoverable for 30
days.

`restic-soundwave` is the account's only IAM user and the one exception to the
no-access-key rule. It can list the bucket and get, put, and delete its objects.
It cannot delete object versions or change the bucket's versioning, lifecycle,
or policy. An administrator creates its key outside OpenTofu, so that it never
reaches state, and keeps it in 1Password:

```sh
aws iam create-access-key --user-name restic-soundwave
```

## SonarCloud token for CI analyses

The repositories in `local.sonarcloud_repositories` send test coverage to
SonarCloud from CI. They read one user token from the encrypted parameter
`/ci/sonarcloud/token` through the role `gha-sonarcloud-scan`, which trusts only
their pull requests and `main`, and can read only that parameter.

- **Source:** the 1Password API Credential item `SonarCloud CI token` in the
  Personal vault, with the token's expiry set on it. Every plan of this stack
  reads the item through `op.env`; neither the plan nor the state holds the
  token.
- **Rotate:** make a new token in SonarCloud, replace the credential and the
  expiry on the item, raise `local.sonarcloud_token_version` in `locals.tf`, and
  apply.
- **Who can read it:** the scan role, AdministratorAccess, and EngineerLead. The
  ReadOnly set and the Plan role are denied its decryption.
- **Repository secret:** each repository holds the
  `gha_sonarcloud_scan_role_arn` output as `AWS_SONARCLOUD_ROLE_ARN`
  ([how to set it](../../docs/rebuild.md#done-by-hand-before-an-apply)). It
  carries the account ID.
- **Skipped runs:** Dependabot and fork pull requests get no OIDC token, so
  their CI skips the analysis and `main` is analyzed after the merge.

<!-- BEGIN_TF_DOCS -->
## Requirements

| Name | Version |
| ---- | ------- |
| <a name="requirement_terraform"></a> [terraform](#requirement\_terraform) | >= 1.10.0 |
| <a name="requirement_aws"></a> [aws](#requirement\_aws) | ~> 6.0 |

## Providers

| Name | Version |
| ---- | ------- |
| <a name="provider_aws"></a> [aws](#provider\_aws) | 6.74.0 |
| <a name="provider_aws.us_east_2"></a> [aws.us\_east\_2](#provider\_aws.us\_east\_2) | 6.74.0 |
| <a name="provider_aws.us_west_2"></a> [aws.us\_west\_2](#provider\_aws.us\_west\_2) | 6.74.0 |

## Modules

No modules.

## Resources

| Name | Type |
| ---- | ---- |
| [aws_accessanalyzer_analyzer.account](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/accessanalyzer_analyzer) | resource |
| [aws_account_alternate_contact.this](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/account_alternate_contact) | resource |
| [aws_budgets_budget.monthly](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/budgets_budget) | resource |
| [aws_budgets_budget.restic_soundwave](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/budgets_budget) | resource |
| [aws_budgets_budget.savings_plans_utilization](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/budgets_budget) | resource |
| [aws_ce_anomaly_monitor.services](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/ce_anomaly_monitor) | resource |
| [aws_ce_anomaly_subscription.services](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/ce_anomaly_subscription) | resource |
| [aws_ce_cost_allocation_tag.backup](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/ce_cost_allocation_tag) | resource |
| [aws_cloudtrail.account](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/cloudtrail) | resource |
| [aws_cloudwatch_event_rule.guardduty_findings](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/cloudwatch_event_rule) | resource |
| [aws_cloudwatch_event_target.guardduty_findings](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/cloudwatch_event_target) | resource |
| [aws_config_configuration_recorder.default](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/config_configuration_recorder) | resource |
| [aws_config_configuration_recorder_status.default](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/config_configuration_recorder_status) | resource |
| [aws_config_delivery_channel.default](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/config_delivery_channel) | resource |
| [aws_ebs_encryption_by_default.this](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/ebs_encryption_by_default) | resource |
| [aws_guardduty_detector.this](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/guardduty_detector) | resource |
| [aws_guardduty_detector.us_east_2](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/guardduty_detector) | resource |
| [aws_guardduty_detector.us_west_2](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/guardduty_detector) | resource |
| [aws_guardduty_detector_feature.disabled](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/guardduty_detector_feature) | resource |
| [aws_guardduty_detector_feature.rds_login_disabled](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/guardduty_detector_feature) | resource |
| [aws_guardduty_detector_feature.us_east_2_disabled](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/guardduty_detector_feature) | resource |
| [aws_guardduty_detector_feature.us_east_2_rds_login_disabled](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/guardduty_detector_feature) | resource |
| [aws_guardduty_detector_feature.us_west_2_disabled](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/guardduty_detector_feature) | resource |
| [aws_guardduty_detector_feature.us_west_2_rds_login_disabled](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/guardduty_detector_feature) | resource |
| [aws_iam_account_password_policy.this](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/iam_account_password_policy) | resource |
| [aws_iam_group.restic_backup](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/iam_group) | resource |
| [aws_iam_group_policy.restic_backup](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/iam_group_policy) | resource |
| [aws_iam_instance_profile.ec2_persephone](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/iam_instance_profile) | resource |
| [aws_iam_openid_connect_provider.github](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/iam_openid_connect_provider) | resource |
| [aws_iam_policy.engineer_lead](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/iam_policy) | resource |
| [aws_iam_role.dlm](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/iam_role) | resource |
| [aws_iam_role.ec2_persephone](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/iam_role) | resource |
| [aws_iam_role.gha_aws_cybris_net_plan](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/iam_role) | resource |
| [aws_iam_role.gha_freebsd_cloud_img_publish](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/iam_role) | resource |
| [aws_iam_role.gha_sonarcloud_scan](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/iam_role) | resource |
| [aws_iam_role_policy.ec2_persephone_session_logs](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/iam_role_policy) | resource |
| [aws_iam_role_policy.gha_aws_cybris_net_plan_deny_sonarcloud_token](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/iam_role_policy) | resource |
| [aws_iam_role_policy.gha_aws_cybris_net_plan_pricing_plans](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/iam_role_policy) | resource |
| [aws_iam_role_policy.gha_aws_cybris_net_plan_state](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/iam_role_policy) | resource |
| [aws_iam_role_policy.gha_freebsd_cloud_img_publish](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/iam_role_policy) | resource |
| [aws_iam_role_policy.gha_sonarcloud_scan](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/iam_role_policy) | resource |
| [aws_iam_role_policy_attachment.dlm](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/iam_role_policy_attachment) | resource |
| [aws_iam_role_policy_attachment.ec2_persephone_ssm](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/iam_role_policy_attachment) | resource |
| [aws_iam_role_policy_attachment.gha_aws_cybris_net_plan_read_only](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/iam_role_policy_attachment) | resource |
| [aws_iam_user.restic_soundwave](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/iam_user) | resource |
| [aws_iam_user_group_membership.restic_soundwave](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/iam_user_group_membership) | resource |
| [aws_identitystore_group.administrators](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/identitystore_group) | resource |
| [aws_identitystore_group.billing](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/identitystore_group) | resource |
| [aws_identitystore_group.engineers](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/identitystore_group) | resource |
| [aws_identitystore_group.read_only](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/identitystore_group) | resource |
| [aws_identitystore_group_membership.admin](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/identitystore_group_membership) | resource |
| [aws_kms_alias.session_manager](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/kms_alias) | resource |
| [aws_kms_key.session_manager](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/kms_key) | resource |
| [aws_s3_bucket.config](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/s3_bucket) | resource |
| [aws_s3_bucket.logs](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/s3_bucket) | resource |
| [aws_s3_bucket.restic_soundwave](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/s3_bucket) | resource |
| [aws_s3_bucket_lifecycle_configuration.config](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/s3_bucket_lifecycle_configuration) | resource |
| [aws_s3_bucket_lifecycle_configuration.logs](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/s3_bucket_lifecycle_configuration) | resource |
| [aws_s3_bucket_lifecycle_configuration.restic_soundwave](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/s3_bucket_lifecycle_configuration) | resource |
| [aws_s3_bucket_ownership_controls.config](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/s3_bucket_ownership_controls) | resource |
| [aws_s3_bucket_ownership_controls.logs](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/s3_bucket_ownership_controls) | resource |
| [aws_s3_bucket_ownership_controls.restic_soundwave](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/s3_bucket_ownership_controls) | resource |
| [aws_s3_bucket_policy.config](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/s3_bucket_policy) | resource |
| [aws_s3_bucket_policy.logs](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/s3_bucket_policy) | resource |
| [aws_s3_bucket_policy.restic_soundwave](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/s3_bucket_policy) | resource |
| [aws_s3_bucket_public_access_block.config](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/s3_bucket_public_access_block) | resource |
| [aws_s3_bucket_public_access_block.logs](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/s3_bucket_public_access_block) | resource |
| [aws_s3_bucket_public_access_block.restic_soundwave](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/s3_bucket_public_access_block) | resource |
| [aws_s3_bucket_server_side_encryption_configuration.config](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/s3_bucket_server_side_encryption_configuration) | resource |
| [aws_s3_bucket_server_side_encryption_configuration.logs](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/s3_bucket_server_side_encryption_configuration) | resource |
| [aws_s3_bucket_server_side_encryption_configuration.restic_soundwave](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/s3_bucket_server_side_encryption_configuration) | resource |
| [aws_s3_bucket_versioning.config](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/s3_bucket_versioning) | resource |
| [aws_s3_bucket_versioning.logs](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/s3_bucket_versioning) | resource |
| [aws_s3_bucket_versioning.restic_soundwave](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/s3_bucket_versioning) | resource |
| [aws_sns_topic.account_alerts](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/sns_topic) | resource |
| [aws_sns_topic_policy.account_alerts](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/sns_topic_policy) | resource |
| [aws_sns_topic_subscription.account_alerts_email](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/sns_topic_subscription) | resource |
| [aws_ssm_document.session_preferences](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/ssm_document) | resource |
| [aws_ssm_parameter.sonarcloud_token](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/ssm_parameter) | resource |
| [aws_ssoadmin_account_assignment.this](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/ssoadmin_account_assignment) | resource |
| [aws_ssoadmin_customer_managed_policy_attachment.engineer_lead](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/ssoadmin_customer_managed_policy_attachment) | resource |
| [aws_ssoadmin_managed_policy_attachment.this](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/ssoadmin_managed_policy_attachment) | resource |
| [aws_ssoadmin_permission_set.administrator](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/ssoadmin_permission_set) | resource |
| [aws_ssoadmin_permission_set.billing](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/ssoadmin_permission_set) | resource |
| [aws_ssoadmin_permission_set.engineer_lead](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/ssoadmin_permission_set) | resource |
| [aws_ssoadmin_permission_set.read_only](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/ssoadmin_permission_set) | resource |
| [aws_ssoadmin_permission_set_inline_policy.guardrails](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/ssoadmin_permission_set_inline_policy) | resource |
| [aws_caller_identity.current](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/data-sources/caller_identity) | data source |
| [aws_iam_policy_document.account_alerts](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/data-sources/iam_policy_document) | data source |
| [aws_iam_policy_document.billing](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/data-sources/iam_policy_document) | data source |
| [aws_iam_policy_document.config_bucket](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/data-sources/iam_policy_document) | data source |
| [aws_iam_policy_document.deny_sonarcloud_token_decrypt](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/data-sources/iam_policy_document) | data source |
| [aws_iam_policy_document.dlm_trust](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/data-sources/iam_policy_document) | data source |
| [aws_iam_policy_document.ec2_persephone_session_logs](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/data-sources/iam_policy_document) | data source |
| [aws_iam_policy_document.ec2_trust](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/data-sources/iam_policy_document) | data source |
| [aws_iam_policy_document.engineer_lead](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/data-sources/iam_policy_document) | data source |
| [aws_iam_policy_document.freebsd_images_publish](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/data-sources/iam_policy_document) | data source |
| [aws_iam_policy_document.github_trust](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/data-sources/iam_policy_document) | data source |
| [aws_iam_policy_document.guardrails](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/data-sources/iam_policy_document) | data source |
| [aws_iam_policy_document.logs_bucket](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/data-sources/iam_policy_document) | data source |
| [aws_iam_policy_document.pricing_plan_read](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/data-sources/iam_policy_document) | data source |
| [aws_iam_policy_document.read_only](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/data-sources/iam_policy_document) | data source |
| [aws_iam_policy_document.restic_backup](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/data-sources/iam_policy_document) | data source |
| [aws_iam_policy_document.restic_soundwave_bucket](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/data-sources/iam_policy_document) | data source |
| [aws_iam_policy_document.session_manager_key](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/data-sources/iam_policy_document) | data source |
| [aws_iam_policy_document.sonarcloud_token_read](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/data-sources/iam_policy_document) | data source |
| [aws_iam_policy_document.state_plan](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/data-sources/iam_policy_document) | data source |
| [aws_identitystore_user.admin](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/data-sources/identitystore_user) | data source |
| [aws_partition.current](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/data-sources/partition) | data source |
| [aws_ssoadmin_instances.this](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/data-sources/ssoadmin_instances) | data source |

## Inputs

| Name | Description | Type | Default | Required |
| ---- | ----------- | ---- | ------- | :------: |
| <a name="input_admin_user_name"></a> [admin\_user\_name](#input\_admin\_user\_name) | The administrator's Identity Center user name, exactly as typed on the start page (not an email, not a role ARN); supplied by op.env, never committed. | `string` | n/a | yes |
| <a name="input_alert_email"></a> [alert\_email](#input\_alert\_email) | Address that receives budget, GuardDuty, and alternate-contact mail; supplied by op.env. | `string` | n/a | yes |
| <a name="input_allowed_regions"></a> [allowed\_regions](#input\_allowed\_regions) | Regions the permission sets may act in; every other region is denied. GuardDuty watches each of them. | `list(string)` | <pre>[<br/>  "us-east-1",<br/>  "us-east-2",<br/>  "us-west-2"<br/>]</pre> | no |
| <a name="input_budget_limit_usd"></a> [budget\_limit\_usd](#input\_budget\_limit\_usd) | Monthly cost budget in USD. | `number` | `70` | no |
| <a name="input_contact_name"></a> [contact\_name](#input\_contact\_name) | Name for the security, billing, and operations alternate contacts; supplied by op.env. | `string` | n/a | yes |
| <a name="input_contact_phone"></a> [contact\_phone](#input\_contact\_phone) | Phone number for the alternate contacts, international format; supplied by op.env. | `string` | n/a | yes |
| <a name="input_contact_title"></a> [contact\_title](#input\_contact\_title) | Title for the alternate contacts; supplied by op.env. | `string` | n/a | yes |
| <a name="input_github_owner"></a> [github\_owner](#input\_github\_owner) | GitHub organisation whose repositories may assume the OIDC roles. | `string` | `"cdf-eagles"` | no |
| <a name="input_github_owner_id"></a> [github\_owner\_id](#input\_github\_owner\_id) | Numeric ID of the GitHub owner; GitHub embeds it in the OpenID Connect subject of repositories created after 2026-07-15 (`repo:<owner>@<id>/<repository>@<id>:...`). | `number` | `59536280` | no |
| <a name="input_github_repository_ids"></a> [github\_repository\_ids](#input\_github\_repository\_ids) | Numeric IDs of the repositories that assume the OIDC roles, by name; part of the subject for repositories on the immutable format. | `map(number)` | <pre>{<br/>  "aws-cybris-net": 1404901186,<br/>  "freebsd-cloud-img": 1129794967,<br/>  "mcp-allowlist-proxy": 1426588999,<br/>  "py-findbig": 1067219043,<br/>  "zpool-status-exporter": 1228990568<br/>}</pre> | no |
| <a name="input_log_retention_days"></a> [log\_retention\_days](#input\_log\_retention\_days) | Days CloudTrail and Config objects are kept before they expire. | `number` | `400` | no |
| <a name="input_region"></a> [region](#input\_region) | Home region: where the single-region resources of this stack live. | `string` | `"us-east-1"` | no |
| <a name="input_sonarcloud_token"></a> [sonarcloud\_token](#input\_sonarcloud\_token) | SonarCloud user token that the CI analyses read from Systems Manager Parameter Store. op.env reads it from 1Password; it is written through a write-only attribute, so neither the plan nor the state holds it. | `string` | n/a | yes |
| <a name="input_state_bucket_name"></a> [state\_bucket\_name](#input\_state\_bucket\_name) | Bucket that stores OpenTofu state, from 00-bootstrap. | `string` | `"cybris-net-tf-bucket"` | no |

## Outputs

| Name | Description |
| ---- | ----------- |
| <a name="output_account_alerts_topic_arn"></a> [account\_alerts\_topic\_arn](#output\_account\_alerts\_topic\_arn) | SNS topic that budget and GuardDuty alerts publish to. |
| <a name="output_dlm_role_arn"></a> [dlm\_role\_arn](#output\_dlm\_role\_arn) | Role that Data Lifecycle Manager assumes for the snapshot policy in 20-platform. |
| <a name="output_engineer_lead_policy_arn"></a> [engineer\_lead\_policy\_arn](#output\_engineer\_lead\_policy\_arn) | Customer-managed policy shared by the EngineerLead permission set and the CI apply role. |
| <a name="output_gha_aws_cybris_net_plan_role_arn"></a> [gha\_aws\_cybris\_net\_plan\_role\_arn](#output\_gha\_aws\_cybris\_net\_plan\_role\_arn) | Role the aws-cybris-net Plan workflow assumes through OIDC. |
| <a name="output_gha_freebsd_cloud_img_publish_role_arn"></a> [gha\_freebsd\_cloud\_img\_publish\_role\_arn](#output\_gha\_freebsd\_cloud\_img\_publish\_role\_arn) | Role the freebsd-cloud-img publish jobs assume through OIDC. |
| <a name="output_gha_sonarcloud_scan_role_arn"></a> [gha\_sonarcloud\_scan\_role\_arn](#output\_gha\_sonarcloud\_scan\_role\_arn) | Role the SonarCloud CI jobs assume through OIDC to read the SonarCloud token; each repository keeps it as the AWS\_SONARCLOUD\_ROLE\_ARN secret. |
| <a name="output_logs_bucket_name"></a> [logs\_bucket\_name](#output\_logs\_bucket\_name) | Bucket that holds the CloudTrail logs. |
| <a name="output_permission_set_arns"></a> [permission\_set\_arns](#output\_permission\_set\_arns) | Permission set ARNs by key, for the plan and apply workflows' documentation. |
| <a name="output_persephone_instance_profile_name"></a> [persephone\_instance\_profile\_name](#output\_persephone\_instance\_profile\_name) | Instance profile for persephone (Systems Manager Session Manager only), attached by 30-hosts/persephone. |
| <a name="output_restic_soundwave_bucket_name"></a> [restic\_soundwave\_bucket\_name](#output\_restic\_soundwave\_bucket\_name) | Bucket that holds the restic backups of soundwave. |
| <a name="output_restic_soundwave_user_name"></a> [restic\_soundwave\_user\_name](#output\_restic\_soundwave\_user\_name) | IAM user whose access key, created outside OpenTofu, restic on soundwave uses. |
| <a name="output_sonarcloud_token_parameter_name"></a> [sonarcloud\_token\_parameter\_name](#output\_sonarcloud\_token\_parameter\_name) | Systems Manager parameter that holds the SonarCloud token. |
<!-- END_TF_DOCS -->
