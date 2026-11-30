import {
  to = aws_s3_bucket.this
  id = var.bucket_name
}

import {
  to = aws_s3_bucket_ownership_controls.this
  id = var.bucket_name
}

import {
  to = aws_s3_bucket_public_access_block.this
  id = var.bucket_name
}

import {
  to = aws_s3_bucket_policy.this
  id = var.bucket_name
}

import {
  to = aws_s3_bucket_versioning.this
  id = var.bucket_name
}

import {
  to = aws_s3_bucket_server_side_encryption_configuration.this
  id = var.bucket_name
}

import {
  to = aws_s3_bucket_lifecycle_configuration.this
  id = var.bucket_name
}

import {
  to = aws_s3_bucket_website_configuration.this
  id = var.bucket_name
}

import {
  to = aws_wafv2_web_acl.this
  id = "${data.aws_wafv2_web_acl.adopted.id}/${local.web_acl_name}/CLOUDFRONT"
}

import {
  to = aws_cloudfront_distribution.this
  id = "E2GYFK0ZVDALQB"
}

import {
  to = aws_pricingplanmanager_subscription.this
  id = var.plan_subscription_arn
}

data "aws_wafv2_web_acl" "adopted" {
  name  = local.web_acl_name
  scope = "CLOUDFRONT"
}
