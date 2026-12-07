data "terraform_remote_state" "account" {
  backend = "s3"

  config = {
    bucket = var.state_bucket_name
    key    = "aws-cybris-net/10-account.tfstate"
    region = var.region
  }
}
