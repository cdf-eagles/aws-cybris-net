output "bucket_arn" {
  description = "The bucket that holds the page and the images."
  value       = aws_s3_bucket.this.arn
}

output "distribution_id" {
  description = "The distribution; the publish workflows invalidate its cache."
  value       = aws_cloudfront_distribution.this.id
}

output "distribution_arn" {
  description = "The distribution's ARN."
  value       = aws_cloudfront_distribution.this.arn
}

output "distribution_domain_name" {
  description = "The distribution's own name, the target of the site hostname's CNAME record."
  value       = aws_cloudfront_distribution.this.domain_name
}

output "web_acl_arn" {
  description = "The web ACL in front of the distribution."
  value       = aws_wafv2_web_acl.this.arn
}

output "certificate_validation_records" {
  description = "DNS records that validate the certificate, for the cybris.net zone."
  value = [
    for o in aws_acm_certificate.this.domain_validation_options : {
      name  = o.resource_record_name
      type  = o.resource_record_type
      value = o.resource_record_value
    }
  ]
}
