# 20-platform

The network and the durable data that every host depends on.

- **Apply with:** the engineer profile, from a workstation, after `10-account`,
  whose Data Lifecycle Manager (DLM) role this stack reads
- **State:** `aws-cybris-net/20-platform.tfstate`

| Area | What it holds |
|---|---|
| Network | the Virtual Private Cloud (VPC), six subnets, gateways, and route tables, on Internet Protocol versions 4 (IPv4) and 6 (IPv6) |
| Security group | one resource per rule. IPv6 is open only for Hypertext Transfer Protocol (HTTP), HTTP Secure (HTTPS), Network Time Protocol (NTP), and echo requests. Secure Shell (SSH) is open only to the IPv4 ranges in `ssh_source_cidrs` |
| Encryption | the `aws/ebs` key, managed by Amazon Web Services (AWS), as the default for Elastic Block Store (EBS) and on every volume |
| Address | the Elastic Internet Protocol (IP) address (EIP) and its reverse record |
| Data | the `home` and `web` volumes, and the DLM policy that snapshots every volume tagged `Backup = daily` at 06:00 Coordinated Universal Time (UTC) and keeps seven |

`30-hosts/persephone` holds the instance, its root volume, the volume
attachments, and the EIP association. AWS's default network access control list
and Dynamic Host Configuration Protocol (DHCP) options, and the key pairs, are
not managed in code.

A volume's key cannot change in place: a changed `kms_key_id` plans a
replacement, which `prevent_destroy` refuses.

## First apply on an empty account

Run every command from this directory. `tofu` is the
[1Password wrapper](../../docs/setup.md#1password-wrapper); this stack has no
`op.env`.

1. **Apply [`10-account`](../10-account/README.md#first-apply-on-an-empty-account)
   first**, as administrator. It creates the DLM role and the engineer's
   permission to pass it.

2. **Switch to the engineer profile:**

   ```sh
   export AWS_PROFILE=cybris-engineer
   aws sso login --profile cybris-engineer
   ```

3. **Plan and read it.** Expect additions only: **0 to destroy, 0 to replace**.

   ```sh
   tofu init
   tofu plan -out tf.plan
   tofu show tf.plan | grep -E "^Plan:|must be replaced|will be destroyed"
   ```

4. **Apply and check:**

   ```sh
   tofu apply tf.plan
   tofu plan -detailed-exitcode; echo "plan exit: $?"
   aws ec2 describe-vpcs --vpc-ids "$(tofu output -raw vpc_id)" --query 'Vpcs[0].Ipv6CidrBlockAssociationSet[0].Ipv6CidrBlockState.State'
   aws ec2 describe-volumes --volume-ids $(tofu output -json data_volume_ids | jq -r '.[]') --query 'Volumes[].Attachments[].State'
   aws ec2 describe-addresses --allocation-ids "$(tofu output -raw eip_allocation_id)" --query 'Addresses[0].AssociationId'
   aws dlm get-lifecycle-policies --query 'Policies[].State'
   ```

   The plan exits 0. The volumes and the address stay unattached until
   `30-hosts/persephone` is applied; on a live account they must stay
   `attached` and associated. The first snapshot appears after 06:00 UTC the
   next day.

If the apply stops because AWS already created the security group's IPv6 egress
rule, add an `import` block for that rule and apply again.

## Retired customer key

The customer Key Management Service (KMS) key was scheduled for deletion on
2026-12-07 with a 30-day wait. Until that ends, these commands bring it back:

```sh
aws kms cancel-key-deletion --key-id ac75f350-ad25-479c-99e2-d9bb78e3e1bf
aws kms enable-key --key-id ac75f350-ad25-479c-99e2-d9bb78e3e1bf
```

## Adopted resources

The identifiers adopted on 2026-10-05 are in git history. The volumes and the
key have been replaced since.

```sh
git show 24f5032:stacks/20-platform/README.md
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
| <a name="provider_aws"></a> [aws](#provider\_aws) | 6.74.0 |
| <a name="provider_terraform"></a> [terraform](#provider\_terraform) | n/a |

## Modules

No modules.

## Resources

| Name | Type |
| ---- | ---- |
| [aws_default_route_table.private](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/default_route_table) | resource |
| [aws_default_security_group.this](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/default_security_group) | resource |
| [aws_dlm_lifecycle_policy.daily](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/dlm_lifecycle_policy) | resource |
| [aws_ebs_default_kms_key.this](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/ebs_default_kms_key) | resource |
| [aws_ebs_volume.data](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/ebs_volume) | resource |
| [aws_egress_only_internet_gateway.this](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/egress_only_internet_gateway) | resource |
| [aws_eip.persephone](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/eip) | resource |
| [aws_eip_domain_name.persephone](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/eip_domain_name) | resource |
| [aws_internet_gateway.this](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/internet_gateway) | resource |
| [aws_route.private_ipv6_default](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/route) | resource |
| [aws_route.public_ipv4_default](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/route) | resource |
| [aws_route.public_ipv6_default](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/route) | resource |
| [aws_route_table.public](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/route_table) | resource |
| [aws_route_table_association.public](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/route_table_association) | resource |
| [aws_security_group.instance](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/security_group) | resource |
| [aws_subnet.private](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/subnet) | resource |
| [aws_subnet.public](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/subnet) | resource |
| [aws_vpc.this](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/vpc) | resource |
| [aws_vpc_security_group_egress_rule.all_ipv4](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/vpc_security_group_egress_rule) | resource |
| [aws_vpc_security_group_egress_rule.all_ipv6](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/vpc_security_group_egress_rule) | resource |
| [aws_vpc_security_group_ingress_rule.icmp_echo_ipv4](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/vpc_security_group_ingress_rule) | resource |
| [aws_vpc_security_group_ingress_rule.icmp_echo_ipv6](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/vpc_security_group_ingress_rule) | resource |
| [aws_vpc_security_group_ingress_rule.public_ipv4](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/vpc_security_group_ingress_rule) | resource |
| [aws_vpc_security_group_ingress_rule.public_ipv6](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/vpc_security_group_ingress_rule) | resource |
| [aws_vpc_security_group_ingress_rule.ssh_ipv4](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/vpc_security_group_ingress_rule) | resource |
| [aws_kms_alias.ebs](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/data-sources/kms_alias) | data source |
| [terraform_remote_state.account](https://registry.terraform.io/providers/hashicorp/terraform/latest/docs/data-sources/remote_state) | data source |

## Inputs

| Name | Description | Type | Default | Required |
| ---- | ----------- | ---- | ------- | :------: |
| <a name="input_region"></a> [region](#input\_region) | Region the platform lives in; the hosts' stacks read it from this stack's outputs. | `string` | `"us-east-1"` | no |
| <a name="input_snapshot_retention_count"></a> [snapshot\_retention\_count](#input\_snapshot\_retention\_count) | Daily snapshots Data Lifecycle Manager keeps per volume. | `number` | `7` | no |
| <a name="input_ssh_source_cidrs"></a> [ssh\_source\_cidrs](#input\_ssh\_source\_cidrs) | IPv4 ranges allowed to reach port 22 from the internet. Empty: SSH reaches the hosts over the Tailscale network only. Set only while a new instance has not yet joined the tailnet. | `list(string)` | `[]` | no |
| <a name="input_state_bucket_name"></a> [state\_bucket\_name](#input\_state\_bucket\_name) | Bucket that stores OpenTofu state, from 00-bootstrap; this stack reads 10-account's outputs from it. | `string` | `"cybris-net-tf-bucket"` | no |

## Outputs

| Name | Description |
| ---- | ----------- |
| <a name="output_data_volume_ids"></a> [data\_volume\_ids](#output\_data\_volume\_ids) | Data volume IDs by role; 30-hosts attaches them. |
| <a name="output_eip_allocation_id"></a> [eip\_allocation\_id](#output\_eip\_allocation\_id) | Allocation ID of the public address; 30-hosts associates it. |
| <a name="output_eip_public_ip"></a> [eip\_public\_ip](#output\_eip\_public\_ip) | The public address of the DNS, NTP, and web services. |
| <a name="output_instance_security_group_id"></a> [instance\_security\_group\_id](#output\_instance\_security\_group\_id) | The security group the hosts attach. |
| <a name="output_kms_key_arn"></a> [kms\_key\_arn](#output\_kms\_key\_arn) | The key that encrypts every volume: the AWS-managed EBS key. |
| <a name="output_private_subnet_ids"></a> [private\_subnet\_ids](#output\_private\_subnet\_ids) | Private subnet IDs by availability-zone letter. |
| <a name="output_public_subnet_ids"></a> [public\_subnet\_ids](#output\_public\_subnet\_ids) | Public subnet IDs by availability-zone letter. |
| <a name="output_vpc_id"></a> [vpc\_id](#output\_vpc\_id) | The VPC every host lives in. |
| <a name="output_vpc_ipv6_cidr_block"></a> [vpc\_ipv6\_cidr\_block](#output\_vpc\_ipv6\_cidr\_block) | The Amazon-provided IPv6 /56 of the VPC. |
<!-- END_TF_DOCS -->
