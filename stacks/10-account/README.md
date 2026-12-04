# 10-account

The account's identity, audit, and alerting baseline: Identity and Access
Management (IAM) Identity Center groups, permission sets, and assignments;
the OpenID Connect (OIDC) provider and the roles GitHub Actions assumes;
the role Data Lifecycle Manager (DLM) assumes for the snapshot policy in
`20-platform`; the `ec2-persephone` instance role and profile (Systems Manager
Session Manager only) that `30-hosts/persephone` attaches, and the Session
Manager preferences that keep every session's transcript in the logs bucket
under `session-manager/` and encrypt the session stream with the
`alias/session-manager` key;
CloudTrail; GuardDuty; Amazon Web Services (AWS) Config (adopted); IAM Access Analyzer; the Simple
Notification Service (SNS) topic that budget and GuardDuty alerts publish to;
the cost budget (adopted); the daily Savings Plans utilization budget; the
Cost Anomaly Detection monitor and its
subscription (adopted); the alternate contacts; the password policy
(adopted); Elastic Block Store (EBS) encryption by default (adopted; the
default key is set by `20-platform`, beside the key); and
the Simple Storage Service (S3) bucket `cybris-soundwave-restic` that holds
the restic backups of soundwave.sleem.net, with the IAM user
`restic-soundwave` that may use only that bucket, and its $2 monthly budget;
and the Systems Manager (SSM) Parameter Store parameter that holds the
SonarCloud token for continuous integration (CI) analyses, with the role
that reads it.

Applied from a workstation with the administrator profile, never from CI. State: `aws-cybris-net/10-account.tfstate`.
First applied 2026-10-05 (17 imported, 67 added, 5 changed, 0 destroyed);
the `import` blocks were removed once the state held the adopted resources.

## Permission sets

| Set | Group | Managed policy | Added | Session |
|---|---|---|---|---|
| AdministratorAccess | administrators | AdministratorAccess | guard rails | 1 h |
| EngineerLead | engineers | PowerUserAccess | `EngineerLead` customer-managed policy (role reads, `PassRole` on `ec2-*` and on the `dlm-snapshots` role, no state-version deletion, no Identity Center writes), guard rails | 8 h |
| ReadOnly | read-only | ReadOnlyAccess | guard rails, a deny on decrypting the SonarCloud token, and reading CloudFront flat-rate plans | 8 h |
| BillingAccess | billing | job-function/Billing | guard rails plus the Cost Anomaly Detection read, create, and update actions (no deletes) | 4 h |

The guard rails are one inline policy on every set: allow the two `signin`
actions the AWS MCP connector needs to open a session (nothing short of
AdministratorAccess grants them); deny every request
outside the allowed regions (`us-east-1`, `us-east-2`, `us-west-2`, chosen
for a later high-availability design) except to global services; deny stopping or deleting
CloudTrail, GuardDuty, Config, and Access Analyzer; deny terminating or
deleting anything tagged `Protected = true` (instances, volumes, addresses,
Virtual Private Clouds (VPCs), Key Management Service (KMS) keys); deny deleting the state, log, and restic backup buckets; deny leaving the
organization or closing the account. An administrator who needs one of those
actions edits this stack, which is the point.

## Secrets and personal data

`op.env` (ignored by git; copy `op.env.example`) supplies the administrator's
Identity Center user name, the alert address, and the alternate contacts'
name, title, and phone number through 1Password references. None of these
appear in code or state outputs. It also supplies the SonarCloud token, which
is a credential: see "SonarCloud token for CI analyses".

## First administrator sign-in on an empty account

A new Identity Center instance holds no permission set, and this stack is
what creates `AdministratorAccess`, which the `cybris` profile uses to apply
`00-bootstrap` and this stack. The first sign-in therefore comes from a
permission set made by hand, which this stack's first apply adopts with
`import` blocks, as the 2026-10-05 apply adopted the set that already
existed. The account's root user is not used: it would need access keys,
which the no-access-key rule forbids. Decided 2026-11-10 (backlog item 526).

1. **Make the set by hand**, in the console, in `us-east-1`, after the
   instance and the administrator user exist: IAM Identity Center,
   Permission sets, Create permission set, Predefined permission set,
   `AdministratorAccess`. Keep the name `AdministratorAccess` exactly, since
   a different name makes the plan replace the set; set the description to
   `Administrator Access` and the session duration to 1 hour, which is what
   `identity-center.tf` declares. Then AWS accounts, select the account,
   Assign users or groups, Users, the administrator user, the set. Only the
   user can be assigned: the groups do not exist until this stack creates
   them.

2. **Sign in** with the `cybris` profile, configured as the repository
   README describes, and apply `00-bootstrap` (root README, "Creating the
   state bucket from nothing").

3. **Adopt the set in the first apply.** Before the first plan of this
   stack, and after the steps in "First apply: the order matters" below that
   apply to a new account, create `imports.tf` here with this content:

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

   The set and its managed policy attachment are both imported, because the
   predefined set arrives with the `AdministratorAccess` managed policy
   attached, and an attachment that exists but is not imported would be
   created again and fail. The identifiers are read from the instance by the
   set's name, so nothing account-specific is typed or committed. The plan
   must show `2 to import` and **0 to destroy, 0 to replace**; the set may
   take an in-place update (its tags, and any field typed differently in the
   console). A `replace` on the set means its name differs: rename it in the
   console, never the code.

4. **After the apply**, sign out and in again, then remove the hand-made
   assignment of the set to the user, since the `administrators` group now
   holds the same set and the stack manages only group assignments. Delete
   `imports.tf` in the commit that records the apply.

   ```sh
   instance=$(aws sso-admin list-instances --query 'Instances[0].InstanceArn' --output text)
   account=$(aws sts get-caller-identity --query Account --output text)
   set=$(tofu state show -no-color aws_ssoadmin_permission_set.administrator | awk '$1 == "arn" {gsub(/"/, "", $3); print $3}')
   aws sso-admin list-account-assignments --instance-arn "$instance" --account-id "$account" --permission-set-arn "$set" --query 'AccountAssignments[].PrincipalType' --output text
   user=$(aws sso-admin list-account-assignments --instance-arn "$instance" --account-id "$account" --permission-set-arn "$set" --query "AccountAssignments[?PrincipalType=='USER'].PrincipalId" --output text)
   aws sso-admin delete-account-assignment --instance-arn "$instance" --target-id "$account" --target-type AWS_ACCOUNT --permission-set-arn "$set" --principal-type USER --principal-id "$user"
   ```

   The listing shows `GROUP` and `USER` before the delete and `GROUP` alone
   when run again afterwards, and `aws sts get-caller-identity --profile
   cybris` still answers after a fresh `aws sso login --profile cybris`.

Proved 2026-11-19 on this account, with the ReadOnly profile and the block
above taken from this README: a plan against an empty local state, with the
live `AdministratorAccess` set standing in for the hand-made one, read `2 to
import, 109 to add, 0 to change, 0 to destroy`, both imported addresses
named; a plan against the real state with the same file and
`-refresh=false` read no changes, so the blocks are inert on a live
account.

## First apply: the order matters (done 2026-10-05; kept for a new account)

Every command runs from this directory with `AWS_PROFILE=cybris` exported and
`op.env` in place; `tofu` is the 1Password wrapper from the repository README.

1. **This account only (skip on a new account): detach the seven redundant managed policies** from the existing
   `AdministratorAccess` permission set, so the plan adopts it without a
   change it cannot express. Then provision the set so the account sees it.

   ```sh
   instance=$(aws sso-admin list-instances --query 'Instances[0].InstanceArn' --output text)
   set=$(aws sso-admin list-permission-sets --instance-arn "$instance" --query 'PermissionSets[0]' --output text)
   for policy in \
     arn:aws:iam::aws:policy/AWSAccountManagementFullAccess \
     arn:aws:iam::aws:policy/AWSBillingConductorFullAccess \
     arn:aws:iam::aws:policy/AWSConfigUserAccess \
     arn:aws:iam::aws:policy/CostOptimizationHubAdminAccess \
     arn:aws:iam::aws:policy/job-function/Billing \
     arn:aws:iam::aws:policy/service-role/AWSCostAndUsageReportAutomationPolicy \
     arn:aws:iam::aws:policy/service-role/AWS_ConfigRole; do
     aws sso-admin detach-managed-policy-from-permission-set --instance-arn "$instance" --permission-set-arn "$set" --managed-policy-arn "$policy"
   done
   aws sso-admin provision-permission-set --instance-arn "$instance" --permission-set-arn "$set" --target-type ALL_PROVISIONED_ACCOUNTS
   ```

2. **Delete the default VPCs** in every region before the region deny
   exists, because afterwards no permission set can reach the regions
   outside the allowed three.
   `sh ../../scripts/delete-default-vpcs.sh` lists them; `--apply` deletes
   those with no network interface attached. (The 16 on this account went
   on 2026-10-05.)

3. **Plan and read it.** Expected, on this account's first apply: 17 to import; adds for everything new
   (groups, permission sets, policies, OIDC, CloudTrail and its bucket,
   GuardDuty, Access Analyzer, SNS, alternate contacts, lifecycle rules);
   in-place updates for the administrator set's session length, the Config
   bucket's default encryption (KMS to Simple Storage Service (S3)-managed keys, SSE-S3), tags, and the EBS default
   key; **0 to destroy, 0 to replace**.

   ```sh
   tofu init
   tofu plan -out tf.plan
   tofu show tf.plan
   ```

4. **Apply**, then confirm the SNS subscription from the mail it sends, sign
   out and in again so the new session length applies, and check:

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

5. **Afterwards, by hand and in this order:** switch the old repositories'
   credentials path off (`tf-cybris-user`'s keys, group, and the unused
   `AdministratorAccess` IAM role, one week apart per key); schedule deletion
   of the three KMS keys nothing references any more
   (`terraform-s3-encryption-key`, `cybris-aws-config-key`,
   `cybris-default-ebs-encryption-key`, 30-day window); disable Security Hub
   once GuardDuty has produced its first findings.

## Cost Anomaly Detection

The monitor `Default-Services-Monitor` (a per-service dimensional monitor)
and its daily email subscription were created by hand in 2023 and are
adopted with `import` blocks in `imports.tf`, whose identifiers are the
monitor and subscription Amazon Resource Names (ARNs) with the account ID
read from `aws_caller_identity`. The subscription's threshold changes from
an impact of at least $100 and at least 40 percent to at least $5 or at
least 20 percent, so that an account that spends about $60 a month can be
alerted. The expected plan is 2 to import, 0 to add, 2 to change (the
subscription's threshold, and tags on both), **0 to destroy, 0 to replace**.
Delete `imports.tf` in the commit that records the apply.

On a near-zero baseline that OR pair alerted daily on anomalies of a few
cents, so since 2026-10-12 the threshold is at least $5 **and** at least 20
percent. The `job-function/Billing` managed policy grants no Cost Anomaly
Detection writes, so BillingAccess's inline policy is the guard rails plus
the anomaly read, create, and update actions; deleting a monitor or a
subscription stays with AdministratorAccess.

## Savings Plans utilization

The account holds a 1-year, no-upfront Amazon Elastic Compute Cloud (EC2)
Instance Savings Plan for the `t3a` family in us-east-1, sized to persephone's `t3a.medium`. It is bought
by hand in the Billing and Cost Management console; OpenTofu does not manage
Savings Plans purchases. The budget `Savings Plans utilization` resets daily
and emails `alert_email` when a day's utilization of the account's Savings
Plans falls below 80 percent, which happens when persephone stops for several
hours or leaves the `t3a` family. Savings Plans utilization data can take up
to 48 hours to appear, so the alert trails the day it reports on.

## Restic backups of soundwave

`cybris-soundwave-restic` takes restic backups from soundwave.sleem.net. It
is private, versioned, and encrypted with SSE-S3 (server-side encryption
with S3-managed keys). Current objects never expire, because restic prunes
its own repository; a deleted or overwritten object is kept as a noncurrent
version for 30 days, and expired delete markers and incomplete multipart
uploads are cleaned up.

The IAM user `restic-soundwave` (path `/service/`) is the account's only IAM
user, an exception to the no-access-key rule decided 2026-10-30. Its policy
sits on the group `restic-backup`: list the bucket, and get, put, and delete
its objects, nothing else, with an explicit deny on deleting object versions
and on changing the bucket's versioning, lifecycle, or policy. An
administrator creates the access key outside OpenTofu, so it never reaches
state, and keeps it in 1Password:

```sh
aws iam create-access-key --user-name restic-soundwave
```

The budget `Restic backups (soundwave)` alerts at $2 a month, actual or
forecast, on costs tagged `Backup = soundwave-restic`; this stack activates
`Backup` as a cost allocation tag so that the budget can filter on it.

## SonarCloud token for CI analyses

The public repositories in `local.sonarcloud_repositories` (mcp-allowlist-proxy,
py-findbig, and zpool-status-exporter) send their test coverage to SonarCloud
from CI instead of SonarCloud's automatic analysis, decided 2026-11-15. Each
analysis reads one SonarCloud user token from the SecureString standard
parameter `/ci/sonarcloud/token`, encrypted with the AWS-managed `aws/ssm`
key, through the role `gha-sonarcloud-scan`, which trusts only pull requests
and `main` of those repositories and may only read that parameter.

The token lives in 1Password as the API Credential item `SonarCloud CI token`
in the Personal vault, tagged `home infrastructure`, with the token's expiry
set on the item as its rotation reminder. `op.env` passes it in
`TF_VAR_sonarcloud_token`, an ephemeral variable that feeds the parameter's
write-only `value_wo` attribute, so neither the plan nor the state holds it.
Every plan of this stack therefore reads the item. To rotate: make a new
token in SonarCloud, replace the credential and the expiry on the item, raise
`local.sonarcloud_token_version` in `locals.tf`, and apply.

The `aws/ssm` key policy lets any principal in the account decrypt through
Systems Manager, and ReadOnlyAccess allows every parameter read, so the
ReadOnly permission set and the Plan role are denied `kms:Decrypt` whenever
the encryption context names this parameter; that covers every read action.
AdministratorAccess and EngineerLead can still read it.

Each repository holds the role's Amazon Resource Name (ARN), the
`gha_sonarcloud_scan_role_arn` output, as the repository secret
`AWS_SONARCLOUD_ROLE_ARN` (it carries the account ID). Dependabot and fork
pull requests receive no OpenID Connect token, so their CI skips the analysis
and `main` is analysed after the merge.

## Not managed here

The 25 Config rules created by hand stay as they are; a conformance pack
replaces them in a later change. Security Hub is disabled by hand rather
than destroyed by code. The CI apply role arrives with the Apply workflow.

<!-- BEGIN_TF_DOCS -->
## Requirements

| Name | Version |
| ---- | ------- |
| <a name="requirement_terraform"></a> [terraform](#requirement\_terraform) | >= 1.10.0 |
| <a name="requirement_aws"></a> [aws](#requirement\_aws) | ~> 6.0 |

## Providers

| Name | Version |
| ---- | ------- |
| <a name="provider_aws"></a> [aws](#provider\_aws) | 6.71.0 |
| <a name="provider_aws.us_east_2"></a> [aws.us\_east\_2](#provider\_aws.us\_east\_2) | 6.71.0 |
| <a name="provider_aws.us_west_2"></a> [aws.us\_west\_2](#provider\_aws.us\_west\_2) | 6.71.0 |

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
