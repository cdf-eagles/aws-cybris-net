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
subscription existed before this stack and were adopted with `import` blocks
on 2026-11-30 (11 imported, 1 added, 4 changed, 0 destroyed; the in-place
changes were default tags and the lifecycle rule's explicit empty filter).
The distribution and the web ACL keep the identifiers and names the console
gave them, because renaming either replaces it. The subscription's Amazon
Resource Name (ARN) carries the account ID, so the adoption run read it and
passed it as a variable; the `import` blocks and that variable were removed
once the state held the adopted resources.

## Distribution

The distribution serves `freebsd-images.cybris.net` with the ACM certificate,
Transport Layer Security (TLS) 1.3 only (`TLSv1.3_2025`), which always uses
CloudFront's hybrid post-quantum key exchange, Server Name Indication (SNI)
only, IPv4 and IPv6, and HTTP redirected to HTTPS. It reads
the bucket through the bucket's REST endpoint with origin access control
(OAC), which signs each request; the bucket policy grants `s3:GetObject` to
CloudFront for this distribution only. Responses carry the AWS managed
`Managed-SecurityHeadersPolicy` headers, HTTP Strict Transport Security
(HSTS) among them, and are cached with `Managed-CachingOptimized`; objects
the publish workflows upload with `Cache-Control: no-cache` are revalidated
on every request, and the images are invalidated after each upload.

The bucket is private: all four public access block settings are on, and
the policy allows only this distribution to read. A missing object reaches
CloudFront as 403, because CloudFront may not list the bucket, so both 403
and 404 show the site's `/error.html` with status 404. The bucket's S3
website endpoint, the address the site had before, redirects every request
to `https://freebsd-images.cybris.net`.

The stack is planned by the Plan workflow with the other CI stacks; it is
applied from a workstation.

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
`aws_acm_certificate_validation` waits until ACM has seen that record, so on
an empty account the certificate is created first (`tofu apply
-target=aws_acm_certificate.this`), the record is added to the zone, and the
rest of the stack is applied afterwards.

The certificate's key is Elliptic Curve Digital Signature Algorithm (ECDSA)
P-384 (`key_algorithm = "EC_secp384r1"`), which ACM issues and renews and
CloudFront accepts for viewers. A change of key algorithm replaces the
certificate: OpenTofu creates the new one, moves the distribution to it, and
then deletes the old one. ACM gives every certificate for the same name in the
same account the same validation record, so a replacement needs no change to
the zone. The stack's Plan check refuses any plan that replaces a resource, so
such a change is applied from its branch before the branch is pushed.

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
