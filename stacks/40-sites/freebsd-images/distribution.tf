resource "aws_cloudfront_distribution" "this" {
  #checkov:skip=CKV_AWS_374:The images are published for anyone, anywhere.
  #checkov:skip=CKV_AWS_310:One bucket is the only origin.
  #checkov:skip=CKV_AWS_86:Access logs cost more than this download site is worth.
  #checkov:skip=CKV2_AWS_47:AWSManagedRulesKnownBadInputsRuleSet is in the web ACL's dynamic rule block, which Checkov does not expand.
  #checkov:skip=CKV_AWS_174:Adopted as found; the next change attaches the certificate.
  #checkov:skip=CKV2_AWS_42:Adopted as found; the next change attaches the certificate.
  #checkov:skip=CKV2_AWS_54:Adopted as found; the next change replaces the website origin.
  #checkov:skip=CKV2_AWS_32:Adopted as found; the next change attaches the security headers policy.

  comment             = "Distribution Site for GitHub Generated, bhyve-compatible FreeBSD RAW Images"
  enabled             = true
  is_ipv6_enabled     = false
  http_version        = "http2and3"
  price_class         = "PriceClass_All"
  default_root_object = "index.html"
  web_acl_id          = aws_wafv2_web_acl.this.arn

  origin {
    origin_id           = local.website_origin_id
    domain_name         = aws_s3_bucket_website_configuration.this.website_endpoint
    connection_attempts = 3
    connection_timeout  = 10

    custom_origin_config {
      http_port                = 80
      https_port               = 443
      origin_protocol_policy   = "http-only"
      origin_ssl_protocols     = ["SSLv3", "TLSv1", "TLSv1.1", "TLSv1.2"]
      origin_read_timeout      = 30
      origin_keepalive_timeout = 5
      ip_address_type          = "ipv4"
    }
  }

  default_cache_behavior {
    target_origin_id       = local.website_origin_id
    viewer_protocol_policy = "redirect-to-https"
    allowed_methods        = ["GET", "HEAD"]
    cached_methods         = ["GET", "HEAD"]
    compress               = true
    cache_policy_id        = data.aws_cloudfront_cache_policy.caching_optimized.id
  }

  restrictions {
    geo_restriction {
      restriction_type = "none"
    }
  }

  viewer_certificate {
    cloudfront_default_certificate = true
  }

  tags = {
    Name = "freebsd-cloud-images"
  }
}
