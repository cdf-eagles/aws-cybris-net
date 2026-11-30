# The CloudFront flat-rate Free plan: a fixed $0 a month with no overage
# charges. A plan covers exactly one distribution and one web ACL.
resource "aws_pricingplanmanager_subscription" "this" {
  plan_family = "CloudFront"
  plan_tier   = "FREE"

  resource_arns = [
    aws_cloudfront_distribution.this.arn,
    aws_wafv2_web_acl.this.arn,
  ]
}
