resource "aws_acm_certificate" "this" {
  domain_name       = var.site_hostname
  key_algorithm     = "EC_secp384r1"
  validation_method = "DNS"

  lifecycle {
    create_before_destroy = true
  }
}

# Waits until ACM has seen the validation record in the cybris.net zone; the
# record is the certificate_validation_records output, written outside AWS.
resource "aws_acm_certificate_validation" "this" {
  certificate_arn         = aws_acm_certificate.this.arn
  validation_record_fqdns = [for o in aws_acm_certificate.this.domain_validation_options : o.resource_record_name]
}
