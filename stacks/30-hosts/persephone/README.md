# 30-hosts/persephone

The host that serves public Domain Name System (DNS), Network Time Protocol
(NTP), and web services: the instance and its root volume, the primary network
interface, the data-volume attachments, the Elastic Internet Protocol (IP)
address (EIP) association, and an alarm.

- **Apply with:** the engineer profile, from a workstation, after `10-account`
  and `20-platform`, whose outputs this stack reads
- **State:** `aws-cybris-net/30-hosts-persephone.tfstate`

Plans ignore changes to the image and the user data, which serve only the first
boot. Only `tofu apply -replace=aws_instance.this`, in
[a rebuild window](#the-rebuild-window), replaces the instance.

- **Alarm:** `StatusCheckFailed` covers the system and instance checks. It fires
  when either of the last two 5-minute periods fails, and notifies the
  `account-alerts` topic then and on recovery.
- **Instance role:** `ec2-persephone` from `10-account`, for Systems Manager
  Session Manager and its transcripts only. Changing the profile neither stops
  nor replaces the instance.
- **Termination protection:** the `Protected = true` guard rail binds only
  Identity Center sessions; `disable_api_termination` binds everyone.
- **Interface address:** set `ipv6_address_count` on the interface, never on the
  instance, where it would replace the instance.

## Secrets and personal data

Copy `op.env.example` to `op.env`, which git ignores, and fill in four 1Password
references: the key pair name, and the name, user ID (UID), and group ID (GID)
of the personal login account. The variables are sensitive and have no default.
The Plan workflow reads the same values from repository secrets.

## User data

`user_data.sh` runs once, as root, at the first boot of a new instance. It:

1. installs `python3` and `sudo`, and gives `ec2-user` a sudo rule without a
   password, for Ansible; installs `amazon-ssm-agent` when the image has no
   `ssm-user`, as FreeBSD's "small" images do not
2. unmounts the image's empty `zroot/home` and keeps it from mounting, so it
   cannot hide the home volume
3. waits up to five minutes for each data volume to attach
4. mounts `/dev/gpt/homedirs` on `/home` and `/dev/gpt/apachedirs` on
   `/usr/local/www/apache24`, after `fsck -p`
5. creates the login account with its UID and GID, `/bin/sh`, no password, and
   no other group, and changes nothing in a home that exists
6. creates `ec2-user` as 1000:1000 in `wheel`, and gives it `/home/ec2-user`
7. gives `/home/ssm-user` to `ssm-user`, whose ID changes whenever its package,
   `amazon-ssm-agent`, is upgraded

It logs to `/var/log/user_data.log`, which ends with
`user_data end <time>, <n> failure(s)`. A second run changes nothing. Anything
it cannot do safely, such as a label on the wrong disk, a file system that needs
more than a preen, a half-finished format, or a UID already taken, it logs and
leaves for a person.

**Formatting new volumes.** The script labels and formats a data volume only
when `format_blank_data_volumes` is true and the disk has no partition table, no
known file system, and no GELI metadata. It does not test the content itself, so
the variable is the safeguard: it is false by default, and any other disk is
left untouched and logged. **Set it only when the data volumes are new and
empty**, by adding `-var format_blank_data_volumes=true` to the `tofu plan` of
the first apply or of a rebuild. The script runs at the first boot only, so
setting it later does nothing until the instance is next replaced.

The login account's UID and GID must be from 500 to 999, below `ec2-user` (1000)
and the image's own accounts (1001 upward).

Everything after the first boot, the login account's password
(`--tags user-config`), shell, and groups included, belongs to the `cybris/`
Ansible root of the `infrastructure` repository.

## First apply on an empty account

First do the [steps made by hand](../../../docs/rebuild.md#done-by-hand-before-an-apply),
which include the image subscription and the key pair. Run every command from
this directory with `op.env` in place; `tofu` is the
[1Password wrapper](../../../docs/setup.md#1password-wrapper).

1. **Plan and read it.** Expect additions only: **0 to destroy, 0 to replace**.
   On a live account, a plan that replaces the instance means an argument
   disagrees with what the account holds: fix the argument.

   The variable lets the first boot format the new data volumes; leave it out if
   they were restored from snapshots.

   ```sh
   export AWS_PROFILE=cybris-engineer
   tofu init
   tofu plan -var format_blank_data_volumes=true -out tf.plan
   tofu show tf.plan | grep -E "^Plan:|must be replaced|will be destroyed|Error"
   ```

2. **Apply and check:**

   ```sh
   tofu apply tf.plan
   tofu plan -detailed-exitcode; echo "plan exit: $?"
   tofu output ipv6_addresses
   aws ec2 describe-instances --instance-ids "$(tofu output -raw instance_id)" --query 'Reservations[0].Instances[0].[State.Name,LaunchTime]'
   aws ec2 describe-instance-attribute --instance-id "$(tofu output -raw instance_id)" --attribute disableApiTermination --query DisableApiTermination.Value
   ```

   The state is `running`; on a live account the launch time and the host's
   uptime are unchanged. The termination-protection read can trail the apply by
   a few seconds, so a plan run at once may still offer that change; the next
   one is clean.

## The rebuild window

A rebuild replaces the instance and its root volume. It keeps the data volumes,
the primary interface with its addresses, and the EIP association. Apply it from
a workstation on the feature branch, because the Plan check refuses any
replacement. The full procedure, with its captures and rollback, is in the
internal runbook.

1. **Lift protection:** set `disable_api_termination = false` and take
   `Protected` off the instance's own tags only. Plan and apply: 0 to add, 1 to
   change, 0 to destroy.
2. **Check that the interface survives.** If its attachment still has
   delete-on-termination on, as on an instance not launched by this stack,
   switch it off:

   ```sh
   aws ec2 modify-network-interface-attribute --network-interface-id <interface id> --attachment AttachmentId=<attachment id>,DeleteOnTermination=false
   ```

3. **Copy the state that lives only on the root volume** to the home volume.
   Then stop the services and the instance, so the data volumes detach from a
   stopped host.
4. **Replace**, always with `-replace`. Without it a plan never rebuilds, and a
   changed `instance_type` alone stops and resizes the old instance in place.

   ```sh
   tofu plan -replace=aws_instance.this -out tf.plan
   tofu show tf.plan | grep -E "^Plan:|must be replaced|will be destroyed|will be updated|Error"
   tofu apply tf.plan
   ```

   Expect 3 to add, 1 to change, 3 to destroy: the instance and the two volume
   attachments replaced, and the alarm's instance dimension updated. A plan that
   touches the interface, the EIP association, the volumes, or the address is
   wrong.
5. **Prove the host and run the Ansible.** Then restore protection, plan, and
   apply: 0 to add, 1 to change, 0 to destroy. The next plan shows no changes,
   and the pull request's Plan check passes.

## Adopted resources

The identifiers adopted on 2026-10-05 are in git history. The instance and the
data volumes have been replaced since.

```sh
git show 24f5032:stacks/30-hosts/persephone/README.md
```

<!-- BEGIN_TF_DOCS -->
## Requirements

| Name | Version |
| ---- | ------- |
| <a name="requirement_terraform"></a> [terraform](#requirement\_terraform) | >= 1.10.0 |
| <a name="requirement_aws"></a> [aws](#requirement\_aws) | ~> 6.0 |

## Providers

| Name | Version |
| ---- | ------- |
| <a name="provider_aws"></a> [aws](#provider\_aws) | 6.75.0 |
| <a name="provider_terraform"></a> [terraform](#provider\_terraform) | n/a |

## Modules

No modules.

## Resources

| Name | Type |
| ---- | ---- |
| [aws_cloudwatch_metric_alarm.status_check_failed](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/cloudwatch_metric_alarm) | resource |
| [aws_eip_association.this](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/eip_association) | resource |
| [aws_instance.this](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/instance) | resource |
| [aws_network_interface.primary](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/network_interface) | resource |
| [aws_volume_attachment.data](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/volume_attachment) | resource |
| [terraform_remote_state.account](https://registry.terraform.io/providers/hashicorp/terraform/latest/docs/data-sources/remote_state) | data source |
| [terraform_remote_state.platform](https://registry.terraform.io/providers/hashicorp/terraform/latest/docs/data-sources/remote_state) | data source |

## Inputs

| Name | Description | Type | Default | Required |
| ---- | ----------- | ---- | ------- | :------: |
| <a name="input_format_blank_data_volumes"></a> [format\_blank\_data\_volumes](#input\_format\_blank\_data\_volumes) | Lets the first boot label and format a data volume that has no partition table, file system, or GELI metadata. Off by default: set it only for a rebuild whose data volumes are new and empty. The user data runs at the first boot only, so changing this later does nothing until the next replacement. | `bool` | `false` | no |
| <a name="input_key_pair_name"></a> [key\_pair\_name](#input\_key\_pair\_name) | Name of the EC2 key pair the instance was launched with; supplied by op.env, never committed, because the name carries an account name. | `string` | n/a | yes |
| <a name="input_login_account_gid"></a> [login\_account\_gid](#input\_login\_account\_gid) | Group ID (GID) of the login account's primary group, which already owns its home directory on the home volume; supplied by op.env, never committed. | `number` | n/a | yes |
| <a name="input_login_account_name"></a> [login\_account\_name](#input\_login\_account\_name) | Name of the personal login account the first boot creates; supplied by op.env, never committed. | `string` | n/a | yes |
| <a name="input_login_account_uid"></a> [login\_account\_uid](#input\_login\_account\_uid) | User ID (UID) of the login account, which already owns its home directory on the home volume; supplied by op.env, never committed. | `number` | n/a | yes |
| <a name="input_region"></a> [region](#input\_region) | Region the host lives in; must match 20-platform. | `string` | `"us-east-1"` | no |
| <a name="input_state_bucket_name"></a> [state\_bucket\_name](#input\_state\_bucket\_name) | Bucket that stores OpenTofu state, from 00-bootstrap; this stack reads 20-platform's outputs from it. | `string` | `"cybris-net-tf-bucket"` | no |

## Outputs

| Name | Description |
| ---- | ----------- |
| <a name="output_instance_id"></a> [instance\_id](#output\_instance\_id) | The instance. |
| <a name="output_ipv6_addresses"></a> [ipv6\_addresses](#output\_ipv6\_addresses) | The IPv6 addresses on the primary interface, for the AAAA records. |
| <a name="output_private_ip"></a> [private\_ip](#output\_private\_ip) | The instance's private IPv4 address. |
<!-- END_TF_DOCS -->
