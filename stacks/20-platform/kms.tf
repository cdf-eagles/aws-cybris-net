# The customer key that encrypted the volumes before they moved to aws/ebs. It
# stays until the last snapshot made with it is deleted.
data "aws_iam_policy_document" "persephone_key" {
  #checkov:skip=CKV_AWS_109:a key policy names its own key as * and must grant the account root kms:*
  #checkov:skip=CKV_AWS_111:a key policy names its own key as * and must grant the account root kms:*
  #checkov:skip=CKV_AWS_356:a key policy names its own key as * and must grant the account root kms:*
  policy_id = "key-default-1"

  statement {
    sid       = "Enable IAM User Permissions"
    effect    = "Allow"
    actions   = ["kms:*"]
    resources = ["*"]

    principals {
      type        = "AWS"
      identifiers = ["arn:${data.aws_partition.current.partition}:iam::${data.aws_caller_identity.current.account_id}:root"]
    }
  }
}

resource "aws_kms_key" "persephone" {
  description             = "persephone.cybris.net KMS Key"
  enable_key_rotation     = true
  rotation_period_in_days = 365
  policy                  = data.aws_iam_policy_document.persephone_key.json

  tags = {
    Name      = "persephone.cybris.net KMS Key"
    Protected = "true"
  }

  lifecycle {
    prevent_destroy = true
  }
}

resource "aws_kms_alias" "persephone" {
  name          = "alias/persephone-kms-key"
  target_key_id = aws_kms_key.persephone.key_id
}

# The AWS-managed EBS key, read by alias; its ARN is what EC2 reports on a
# volume, so comparing it with a volume's key shows no difference.
data "aws_kms_alias" "ebs" {
  name = "alias/aws/ebs"
}

# New volumes default to the AWS-managed key.
resource "aws_ebs_default_kms_key" "this" {
  key_arn = data.aws_kms_alias.ebs.target_key_arn
}
