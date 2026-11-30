# 40-sites/freebsd-images

The download site of
[freebsd-cloud-img](https://github.com/cdf-eagles/freebsd-cloud-img): the
`freebsd-images` Simple Storage Service (S3) bucket that holds its page and
monthly images, the CloudFront distribution in front of it, the AWS WAF web
access control list (ACL) attached to the distribution, the CloudFront
flat-rate Free plan that covers both, and the AWS Certificate Manager (ACM)
certificate for `freebsd-images.cybris.net`.

Applied from a workstation with the engineer profile. State:
`aws-cybris-net/40-sites-freebsd-images.tfstate`. The stack reads no other
stack.

## Adoption

The bucket, its settings, the distribution, the web ACL, and the plan
subscription existed before this stack and are adopted by `imports.tf`. The
distribution and the web ACL keep the identifiers and names the console gave
them, because renaming either replaces it. The subscription's Amazon Resource
Name (ARN) carries the account ID, so it is never committed: the adoption run
reads it and passes it as `TF_VAR_plan_subscription_arn`, for example

```sh
aws sso login --profile cybris-engineer --use-device-code
export AWS_PROFILE=cybris-engineer
cd stacks/40-sites/freebsd-images
TF_VAR_plan_subscription_arn="$(aws pricing-plan-manager list-subscriptions \
  --query "subscriptionSummaries[?contains(resourceArns, '$(aws cloudfront get-distribution \
  --id E2GYFK0ZVDALQB --query Distribution.ARN --output text)')].arn | [0]" --output text)"
export TF_VAR_plan_subscription_arn
tofu init
tofu plan -out tf.plan
```

The plan must read 11 to import, 1 to add (the certificate), and **0 to
destroy, 0 to replace**; the in-place changes are the provider's default tags.
`imports.tf` and the variable are removed once the state holds the adopted
resources.

## Plan

A flat-rate plan covers exactly one distribution and one web ACL, so the web
ACL is part of the plan and stays attached. The Free plan charges nothing and
has no overage charges: past its monthly allowance of 1 million requests and
100 GB, CloudFront may slow delivery but bills nothing. It allows only AWS
managed response headers policies, not custom ones.

## Certificate

The certificate is validated by a DNS record in the `cybris.net` zone, which
is served by persephone.cybris.net and FreeDNS, not Route 53. The
`certificate_validation_records` output gives the record; it goes into the
zone through the `cybris/` root of the `infrastructure` repository.

<!-- BEGIN_TF_DOCS -->
## Requirements

| Name | Version |
| ---- | ------- |
| <a name="requirement_terraform"></a> [terraform](#requirement\_terraform) | >= 1.10.0 |
| <a name="requirement_aws"></a> [aws](#requirement\_aws) | ~> 6.69 |

## Providers

| Name | Version |
| ---- | ------- |
| <a name="provider_aws"></a> [aws](#provider\_aws) | 6.74.0 |

## Modules

No modules.

## Resources

| Name | Type |
| ---- | ---- |
| [aws_acm_certificate.this](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/acm_certificate) | resource |
| [aws_cloudfront_distribution.this](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/cloudfront_distribution) | resource |
| [aws_pricingplanmanager_subscription.this](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/pricingplanmanager_subscription) | resource |
| [aws_s3_bucket.this](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/s3_bucket) | resource |
| [aws_s3_bucket_lifecycle_configuration.this](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/s3_bucket_lifecycle_configuration) | resource |
| [aws_s3_bucket_ownership_controls.this](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/s3_bucket_ownership_controls) | resource |
| [aws_s3_bucket_policy.this](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/s3_bucket_policy) | resource |
| [aws_s3_bucket_public_access_block.this](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/s3_bucket_public_access_block) | resource |
| [aws_s3_bucket_server_side_encryption_configuration.this](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/s3_bucket_server_side_encryption_configuration) | resource |
| [aws_s3_bucket_versioning.this](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/s3_bucket_versioning) | resource |
| [aws_s3_bucket_website_configuration.this](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/s3_bucket_website_configuration) | resource |
| [aws_wafv2_web_acl.this](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/wafv2_web_acl) | resource |
| [aws_cloudfront_cache_policy.caching_optimized](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/data-sources/cloudfront_cache_policy) | data source |
| [aws_iam_policy_document.bucket](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/data-sources/iam_policy_document) | data source |
| [aws_partition.current](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/data-sources/partition) | data source |
| [aws_wafv2_web_acl.adopted](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/data-sources/wafv2_web_acl) | data source |

## Inputs

| Name | Description | Type | Default | Required |
| ---- | ----------- | ---- | ------- | :------: |
| <a name="input_bucket_name"></a> [bucket\_name](#input\_bucket\_name) | Bucket that holds the freebsd-cloud-img page and images. | `string` | `"freebsd-images"` | no |
| <a name="input_plan_subscription_arn"></a> [plan\_subscription\_arn](#input\_plan\_subscription\_arn) | ARN of the CloudFront flat-rate plan subscription that already covers the distribution. Needed only while imports.tf adopts it; supplied at run time, never committed, because it carries the account ID. | `string` | `null` | no |
| <a name="input_region"></a> [region](#input\_region) | Region of the bucket, the certificate, and the web ACL. | `string` | `"us-east-1"` | no |
| <a name="input_site_hostname"></a> [site\_hostname](#input\_site\_hostname) | Name the distribution serves; its records are in the cybris.net zone, outside AWS. | `string` | `"freebsd-images.cybris.net"` | no |

## Outputs

| Name | Description |
| ---- | ----------- |
| <a name="output_bucket_arn"></a> [bucket\_arn](#output\_bucket\_arn) | The bucket that holds the page and the images. |
| <a name="output_certificate_validation_records"></a> [certificate\_validation\_records](#output\_certificate\_validation\_records) | DNS records that validate the certificate, for the cybris.net zone. |
| <a name="output_distribution_arn"></a> [distribution\_arn](#output\_distribution\_arn) | The distribution's ARN. |
| <a name="output_distribution_domain_name"></a> [distribution\_domain\_name](#output\_distribution\_domain\_name) | The distribution's own name, the target of the site hostname's CNAME record. |
| <a name="output_distribution_id"></a> [distribution\_id](#output\_distribution\_id) | The distribution; the publish workflows invalidate its cache. |
| <a name="output_web_acl_arn"></a> [web\_acl\_arn](#output\_web\_acl\_arn) | The web ACL in front of the distribution. |
<!-- END_TF_DOCS -->
