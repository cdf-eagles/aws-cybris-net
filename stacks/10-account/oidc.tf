resource "aws_iam_openid_connect_provider" "github" {
  url            = "https://${local.github_oidc_issuer}"
  client_id_list = ["sts.amazonaws.com"]
}

data "aws_iam_policy_document" "github_trust" {
  # The plan role also trusts main, for Plan's runs on a push of main and weekly.
  # The SonarCloud role trusts pull requests and main in each repository whose
  # CI analysis reports test coverage (sonarcloud.tf).
  for_each = {
    freebsd_cloud_img_publish = { repositories = ["freebsd-cloud-img"], claims = ["ref:refs/heads/main"] }
    aws_cybris_net_plan       = { repositories = ["aws-cybris-net"], claims = ["pull_request", "ref:refs/heads/main"] }
    sonarcloud_scan           = { repositories = local.sonarcloud_repositories, claims = ["pull_request", "ref:refs/heads/main"] }
  }

  statement {
    effect  = "Allow"
    actions = ["sts:AssumeRoleWithWebIdentity"]

    principals {
      type        = "Federated"
      identifiers = [aws_iam_openid_connect_provider.github.arn]
    }

    condition {
      test     = "StringEquals"
      variable = "${local.github_oidc_issuer}:aud"
      values   = ["sts.amazonaws.com"]
    }

    # GitHub issues the subject in one of two exact shapes: the original
    # `repo:<owner>/<repository>:<claim>`, and the immutable form carrying the
    # owner and repository IDs, which every repository created after
    # 2026-07-15 gets. Both are listed, neither is a wildcard.
    condition {
      test     = "StringEquals"
      variable = "${local.github_oidc_issuer}:sub"
      values = flatten([for repository in each.value.repositories : [for claim in each.value.claims : [
        "repo:${var.github_owner}/${repository}:${claim}",
        "repo:${var.github_owner}@${var.github_owner_id}/${repository}@${var.github_repository_ids[repository]}:${claim}",
      ]]])
    }
  }
}

# freebsd-cloud-img publishes its images and web page with `aws s3 sync`.
resource "aws_iam_role" "gha_freebsd_cloud_img_publish" {
  name                 = "gha-freebsd-cloud-img-publish"
  description          = "GitHub Actions in freebsd-cloud-img, main branch only: publish to the freebsd-images bucket and invalidate its distribution."
  assume_role_policy   = data.aws_iam_policy_document.github_trust["freebsd_cloud_img_publish"].json
  max_session_duration = 3600
}

data "aws_iam_policy_document" "freebsd_images_publish" {
  statement {
    sid       = "ListBucket"
    effect    = "Allow"
    actions   = ["s3:ListBucket"]
    resources = ["arn:${data.aws_partition.current.partition}:s3:::freebsd-images"]
  }

  statement {
    sid    = "WriteObjects"
    effect = "Allow"
    actions = [
      "s3:PutObject",
      "s3:AbortMultipartUpload",
    ]
    resources = ["arn:${data.aws_partition.current.partition}:s3:::freebsd-images/*"]
  }

  # The account's only distribution fronts the bucket (40-sites/freebsd-images);
  # a publish clears its cached copies.
  statement {
    sid       = "InvalidateCache"
    effect    = "Allow"
    actions   = ["cloudfront:CreateInvalidation"]
    resources = ["arn:${data.aws_partition.current.partition}:cloudfront::${local.account_id}:distribution/*"]
  }
}

resource "aws_iam_role_policy" "gha_freebsd_cloud_img_publish" {
  name   = "publish-freebsd-images"
  role   = aws_iam_role.gha_freebsd_cloud_img_publish.id
  policy = data.aws_iam_policy_document.freebsd_images_publish.json
}

# aws-cybris-net plans pull requests, every push of main, and weekly: read
# everything, hold the state lock.
resource "aws_iam_role" "gha_aws_cybris_net_plan" {
  name                 = "gha-aws-cybris-net-plan"
  description          = "GitHub Actions in aws-cybris-net, pull requests and the main branch: tofu plan."
  assume_role_policy   = data.aws_iam_policy_document.github_trust["aws_cybris_net_plan"].json
  max_session_duration = 3600
}

resource "aws_iam_role_policy_attachment" "gha_aws_cybris_net_plan_read_only" {
  role       = aws_iam_role.gha_aws_cybris_net_plan.name
  policy_arn = "arn:${data.aws_partition.current.partition}:iam::aws:policy/ReadOnlyAccess"
}

data "aws_iam_policy_document" "state_plan" {
  statement {
    sid       = "ReadState"
    effect    = "Allow"
    actions   = ["s3:GetObject", "s3:ListBucket"]
    resources = [local.state_bucket_arn, "${local.state_bucket_arn}/*"]
  }

  statement {
    sid       = "HoldStateLock"
    effect    = "Allow"
    actions   = ["s3:PutObject", "s3:DeleteObject"]
    resources = ["${local.state_bucket_arn}/aws-cybris-net/*.tflock"]
  }
}

resource "aws_iam_role_policy" "gha_aws_cybris_net_plan_state" {
  name   = "read-state-and-lock"
  role   = aws_iam_role.gha_aws_cybris_net_plan.id
  policy = data.aws_iam_policy_document.state_plan.json
}

resource "aws_iam_role_policy" "gha_aws_cybris_net_plan_pricing_plans" {
  name   = "read-pricing-plans"
  role   = aws_iam_role.gha_aws_cybris_net_plan.id
  policy = data.aws_iam_policy_document.pricing_plan_read.json
}
