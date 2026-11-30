variable "region" {
  description = "Region of the bucket, the certificate, and the web ACL."
  type        = string
  default     = "us-east-1"

  validation {
    condition     = var.region == "us-east-1"
    error_message = "CloudFront takes certificates and CLOUDFRONT-scope web ACLs only from us-east-1."
  }
}

variable "bucket_name" {
  description = "Bucket that holds the freebsd-cloud-img page and images."
  type        = string
  default     = "freebsd-images"
}

variable "site_hostname" {
  description = "Name the distribution serves; its records are in the cybris.net zone, outside AWS."
  type        = string
  default     = "freebsd-images.cybris.net"
}

variable "plan_subscription_arn" {
  description = "ARN of the CloudFront flat-rate plan subscription that already covers the distribution. Needed only while imports.tf adopts it; supplied at run time, never committed, because it carries the account ID."
  type        = string
  default     = null
}
