# 40-sites/freebsd-images

The download site of
[freebsd-cloud-img](https://github.com/cdf-eagles/freebsd-cloud-img),
<https://freebsd-images.cybris.net>: a private Simple Storage Service (S3)
bucket behind CloudFront.

- **Apply with:** the engineer profile, from a workstation; it reads no other
  stack
- **State:** `aws-cybris-net/40-sites-freebsd-images.tfstate`

## How it serves

- **Bucket:** all public access is blocked. The bucket policy lets only this
  distribution read, through origin access control. The bucket's old website
  endpoint redirects to the site.
- **Connections:** Hypertext Transfer Protocol (HTTP) redirects to HTTP Secure
  (HTTPS), which accepts only Transport Layer Security (TLS) 1.3
  (`TLSv1.3_2025`) and needs Server Name Indication (SNI).
- **Caching:** objects uploaded with `Cache-Control: no-cache` are revalidated
  on every request. The publish workflows invalidate the cache after each
  upload.
- **Old versions:** each upload keeps the image it replaces as an old version,
  in S3 Glacier Instant Retrieval, until the lifecycle rule in `bucket.tf`
  deletes it. Copying one back over the current object restores it at once,
  for a retrieval fee.
- **Errors:** a missing object reaches CloudFront as 403, so 403 and 404 both
  show `/error.html` with status 404.
- **Names:** do not rename the distribution's web access control list (ACL); a
  rename replaces it.

## Plan

The CloudFront flat-rate Free plan covers exactly one distribution and one web
ACL, so the web ACL stays attached. Past 1 million requests or 100 GB a month,
CloudFront may slow delivery but bills nothing. The plan allows only response
headers policies managed by Amazon Web Services (AWS), not custom ones.

## Certificate

AWS Certificate Manager (ACM) validates the certificate by a Domain Name System
(DNS) record in the `cybris.net` zone, which is not in Route 53. Add the record
through the `cybris/` root of the `infrastructure` repository.

On an empty account, in this order:

1. Create the certificate and read its record:

   ```sh
   export AWS_PROFILE=cybris-engineer
   tofu init
   tofu apply -target=aws_acm_certificate.this
   tofu output certificate_validation_records
   ```

2. Add the record to the zone.
3. Apply the rest of the stack, which waits until ACM has seen the record:

   ```sh
   tofu apply
   ```

A changed `key_algorithm` replaces the certificate: OpenTofu creates the new
one, moves the distribution to it, and deletes the old one. The validation
record stays the same. The Plan check refuses any replacement, so apply such a
change from its branch before pushing the branch.

<!-- BEGIN_TF_DOCS -->
## Requirements

| Name | Version |
| ---- | ------- |
| <a name="requirement_terraform"></a> [terraform](#requirement\_terraform) | >= 1.10.0 |
| <a name="requirement_aws"></a> [aws](#requirement\_aws) | ~> 6.69 |

## Providers

| Name | Version |
| ---- | ------- |
| <a name="provider_aws"></a> [aws](#provider\_aws) | 6.75.0 |

## Modules

No modules.

## Resources

| Name | Type |
| ---- | ---- |
| [aws_acm_certificate.this](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/acm_certificate) | resource |
| [aws_acm_certificate_validation.this](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/acm_certificate_validation) | resource |
| [aws_cloudfront_distribution.this](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/cloudfront_distribution) | resource |
| [aws_cloudfront_origin_access_control.this](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/cloudfront_origin_access_control) | resource |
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
| [aws_cloudfront_response_headers_policy.security_headers](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/data-sources/cloudfront_response_headers_policy) | data source |
| [aws_iam_policy_document.bucket](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/data-sources/iam_policy_document) | data source |
| [aws_partition.current](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/data-sources/partition) | data source |

## Inputs

| Name | Description | Type | Default | Required |
| ---- | ----------- | ---- | ------- | :------: |
| <a name="input_bucket_name"></a> [bucket\_name](#input\_bucket\_name) | Bucket that holds the freebsd-cloud-img page and images. | `string` | `"freebsd-images"` | no |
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
