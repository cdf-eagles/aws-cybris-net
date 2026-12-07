# The AWS-managed EBS key, read by alias; its ARN is what EC2 reports on a
# volume, so comparing it with a volume's key shows no difference.
data "aws_kms_alias" "ebs" {
  name = "alias/aws/ebs"
}

# New volumes default to the AWS-managed key.
resource "aws_ebs_default_kms_key" "this" {
  key_arn = data.aws_kms_alias.ebs.target_key_arn
}
