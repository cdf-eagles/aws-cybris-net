locals {
  default_tags = {
    Project     = "cybris.net"
    Environment = "production"
    Owner       = "infrastructure"
    ManagedBy   = "opentofu"
    Repository  = "aws-cybris-net"
    Stack       = "40-sites-freebsd-images"
  }

  bucket_arn = "arn:${data.aws_partition.current.partition}:s3:::${var.bucket_name}"

  # The origin ID the console gave the distribution when it was created.
  website_origin_id = "freebsd-images.s3-website-us-east-1.amazonaws.com-mk5synv1lla"

  # The web ACL CloudFront created with the distribution; its name is the
  # one it was created with, since a rename replaces it.
  web_acl_name = "CreatedByCloudFront-4de7e2a9"
  managed_rule_groups = [
    "AWSManagedRulesAmazonIpReputationList",
    "AWSManagedRulesCommonRuleSet",
    "AWSManagedRulesKnownBadInputsRuleSet",
  ]
}
