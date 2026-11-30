terraform {
  required_version = ">= 1.10.0"

  required_providers {
    aws = {
      source = "hashicorp/aws"
      # aws_pricingplanmanager_subscription first shipped in 6.69.0.
      version = "~> 6.69"
    }
  }

  backend "s3" {
    bucket       = "cybris-net-tf-bucket"
    key          = "aws-cybris-net/40-sites-freebsd-images.tfstate"
    region       = "us-east-1"
    encrypt      = true
    use_lockfile = true
  }
}
