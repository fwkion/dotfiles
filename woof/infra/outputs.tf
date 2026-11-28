output "tag_url" {
  description = "Encode exactly this in the tag's QR code."
  value       = "HTTPS://${upper(var.domain_name)}/T/${var.tag_key}"
}

output "site_url" {
  value = "https://${var.domain_name}"
}

output "cloudfront_domain" {
  value = aws_cloudfront_distribution.site.domain_name
}

output "cloudfront_distribution_id" {
  value = aws_cloudfront_distribution.site.id
}

output "dns_records_to_add" {
  description = "Only when route53_zone_id is null: add these at your DNS provider. The first validates the HTTPS certificate; the second points the site at CloudFront."
  value = var.route53_zone_id != null ? [] : concat(
    [for o in aws_acm_certificate.site.domain_validation_options : {
      purpose = "certificate validation"
      type    = o.resource_record_type
      name    = o.resource_record_name
      value   = o.resource_record_value
    }],
    [{
      purpose = "site"
      type    = "CNAME"
      name    = "${var.domain_name}."
      value   = "${aws_cloudfront_distribution.site.domain_name}."
    }],
  )
}

output "telegram_token_parameter" {
  value = aws_ssm_parameter.telegram_token.name
}

output "set_telegram_token_command" {
  description = "Run once (and after rotating the bot token). Paste the token when prompted; it never touches Terraform."
  value       = "read -rsp 'Telegram bot token: ' T && echo && aws ssm put-parameter --region ${var.region} --name ${aws_ssm_parameter.telegram_token.name} --type SecureString --overwrite --value \"$T\" && unset T"
}

output "dynamodb_table" {
  value = aws_dynamodb_table.events.name
}

output "lambda_log_group" {
  value = aws_cloudwatch_log_group.api.name
}
