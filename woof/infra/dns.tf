# ---------------------------------------------------------------------------
# HTTPS certificate (us-east-1, for CloudFront) and DNS.
#
# With route53_zone_id set, Terraform creates every record itself.
# Without it, DNS lives elsewhere (e.g. GoDaddy): see the two-step apply in
# README.md and the dns_records_to_add output.

resource "aws_acm_certificate" "site" {
  provider          = aws.us_east_1
  domain_name       = var.domain_name
  validation_method = "DNS"

  lifecycle {
    create_before_destroy = true
  }
}

resource "aws_route53_record" "cert_validation" {
  for_each = var.route53_zone_id == null ? {} : {
    for o in aws_acm_certificate.site.domain_validation_options : o.domain_name => o
  }

  zone_id         = var.route53_zone_id
  name            = each.value.resource_record_name
  type            = each.value.resource_record_type
  records         = [each.value.resource_record_value]
  ttl             = 300
  allow_overwrite = true
}

# Waits until the certificate is issued (with manual DNS: until you have
# added the validation CNAME).
resource "aws_acm_certificate_validation" "site" {
  provider                = aws.us_east_1
  certificate_arn         = aws_acm_certificate.site.arn
  validation_record_fqdns = var.route53_zone_id == null ? null : [for r in aws_route53_record.cert_validation : r.fqdn]

  timeouts {
    create = "2h"
  }
}

resource "aws_route53_record" "site" {
  for_each = var.route53_zone_id == null ? toset([]) : toset(["A", "AAAA"])

  zone_id = var.route53_zone_id
  name    = var.domain_name
  type    = each.value

  alias {
    name                   = aws_cloudfront_distribution.site.domain_name
    zone_id                = aws_cloudfront_distribution.site.hosted_zone_id
    evaluate_target_health = false
  }
}
