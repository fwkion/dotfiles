variable "region" {
  description = "AWS region for the bucket, Lambda, DynamoDB and SSM parameter."
  type        = string
  default     = "eu-west-2"
}

variable "name_prefix" {
  description = "Prefix for resource names."
  type        = string
  default     = "woof"
}

variable "domain_name" {
  description = "Public hostname of the site."
  type        = string
  default     = "woof.fwkion.com"
}

variable "route53_zone_id" {
  description = "Route 53 hosted zone for the domain's parent (fwkion.com). If set, Terraform creates the certificate-validation and site records. If null, add the records from the dns_records_to_add output at your DNS provider."
  type        = string
  default     = null
}

variable "tag_key" {
  description = "Key in the tag's QR code URL, HTTPS://WOOF.FWKION.COM/T/<tag_key>. Only requests carrying it reach the API. Changing it means printing a new tag."
  type        = string
  default     = "CJPRGKK7"

  validation {
    condition     = can(regex("^[A-Z0-9]{4,32}$", var.tag_key))
    error_message = "Use 4 to 32 capital letters and digits, so the QR code stays in compact alphanumeric mode."
  }
}

variable "telegram_chat_ids" {
  description = "Comma-separated Telegram chat ids to notify."
  type        = string
}

variable "dog_name" {
  description = "Used in your Telegram notifications only, never on the page."
  type        = string
  default     = "Ollie"
}

variable "display_tz" {
  description = "Time zone for timestamps in notifications."
  type        = string
  default     = "Europe/London"
}

variable "owner_phone" {
  description = "Optional phone number shown to finders as Call / WhatsApp buttons, e.g. +447700900123. Empty hides them."
  type        = string
  default     = ""
}

variable "w3w_api_key" {
  description = "Optional what3words API key, to turn what3words addresses into map pins in notifications."
  type        = string
  default     = ""
  sensitive   = true
}

variable "lambda_runtime" {
  description = "Lambda Node.js runtime."
  type        = string
  default     = "nodejs22.x"
}

variable "lambda_reserved_concurrency" {
  description = "Cap on concurrent Lambda executions (abuse/billing guard). null = no cap. New AWS accounts with a total limit of 10 can't reserve any; leave null there."
  type        = number
  default     = null
}

variable "log_retention_days" {
  description = "How long to keep Lambda logs."
  type        = number
  default     = 30
}

variable "price_class" {
  description = "CloudFront price class. PriceClass_100 = North America and Europe edges (cheapest)."
  type        = string
  default     = "PriceClass_100"
}

variable "invalidate_on_deploy" {
  description = "Run `aws cloudfront create-invalidation` (needs the AWS CLI locally) when site files change, so visitors get them immediately."
  type        = bool
  default     = true
}
