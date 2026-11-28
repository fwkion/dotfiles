# Offline tests: `terraform test` in infra/ (no AWS account needed; the AWS
# provider is mocked).

mock_provider "aws" {
  mock_data "aws_caller_identity" {
    defaults = { account_id = "123456789012" }
  }
  mock_resource "aws_lambda_function_url" {
    defaults = { function_url = "https://abc123.lambda-url.eu-west-2.on.aws/" }
  }
  mock_resource "aws_iam_role" {
    defaults = { arn = "arn:aws:iam::123456789012:role/woof-api" }
  }
  mock_resource "aws_ssm_parameter" {
    defaults = { arn = "arn:aws:ssm:eu-west-2:123456789012:parameter/woof/telegram-bot-token" }
  }
  mock_resource "aws_dynamodb_table" {
    defaults = { arn = "arn:aws:dynamodb:eu-west-2:123456789012:table/woof-events" }
  }
  mock_resource "aws_cloudwatch_log_group" {
    defaults = { arn = "arn:aws:logs:eu-west-2:123456789012:log-group:/aws/lambda/woof-api" }
  }
  mock_resource "aws_s3_bucket" {
    defaults = {
      arn                         = "arn:aws:s3:::woof-site-123456789012"
      bucket_regional_domain_name = "woof-site-123456789012.s3.eu-west-2.amazonaws.com"
    }
  }
  mock_resource "aws_lambda_function" {
    defaults = { arn = "arn:aws:lambda:eu-west-2:123456789012:function:woof-api" }
  }
  mock_resource "aws_cloudfront_function" {
    defaults = { arn = "arn:aws:cloudfront::123456789012:function/woof-fn" }
  }
  mock_resource "aws_cloudfront_distribution" {
    defaults = {
      domain_name    = "d111111abcdef8.cloudfront.net"
      arn            = "arn:aws:cloudfront::123456789012:distribution/E2EXAMPLE"
      hosted_zone_id = "Z2FDTNDATAQYW2"
    }
  }
}

mock_provider "aws" {
  alias = "us_east_1"
  mock_resource "aws_acm_certificate" {
    defaults = {
      arn = "arn:aws:acm:us-east-1:123456789012:certificate/abc"
      domain_validation_options = [{
        domain_name           = "woof.fwkion.com"
        resource_record_name  = "_x1.woof.fwkion.com."
        resource_record_type  = "CNAME"
        resource_record_value = "_y1.acm-validations.aws."
      }]
    }
  }
}

variables {
  telegram_chat_ids    = "111,222"
  invalidate_on_deploy = false # don't call the AWS CLI from tests
}

run "dns_elsewhere" {
  command = apply

  assert {
    condition     = length(aws_route53_record.site) == 0 && length(aws_route53_record.cert_validation) == 0
    error_message = "No Route 53 records without a zone id."
  }
  assert {
    condition     = output.tag_url == "HTTPS://WOOF.FWKION.COM/T/CJPRGKK7"
    error_message = "Tag URL must be all caps with the key."
  }
  assert {
    condition = (
      length(output.dns_records_to_add) == 2 &&
      output.dns_records_to_add[1].value == "d111111abcdef8.cloudfront.net." &&
      output.dns_records_to_add[0].name == "_x1.woof.fwkion.com."
    )
    error_message = "Manual DNS needs the validation CNAME and the site CNAME."
  }
  assert {
    condition     = strcontains(aws_cloudfront_function.api_gate.code, "var TAG_KEY = 'CJPRGKK7';")
    error_message = "Edge gate must carry the tag key."
  }
  assert {
    condition     = strcontains(aws_s3_object.config.content, "tagKey: \"CJPRGKK7\"")
    error_message = "Deployed config.js must carry the tag key."
  }
  assert {
    condition     = aws_lambda_function.api.environment[0].variables.TAG_KEY == "CJPRGKK7" && aws_lambda_function.api.environment[0].variables.TELEGRAM_CHAT_IDS == "111,222"
    error_message = "Lambda must get the tag key and chat ids."
  }
  assert {
    condition     = !contains(keys(aws_lambda_function.api.environment[0].variables), "W3W_API_KEY") && !contains(keys(aws_lambda_function.api.environment[0].variables), "TELEGRAM_BOT_TOKEN")
    error_message = "No w3w key unless set, and the bot token never goes in the environment."
  }
  assert {
    condition     = local.lambda_url_host == "abc123.lambda-url.eu-west-2.on.aws"
    error_message = "Lambda origin must be the bare URL host."
  }
  assert {
    condition     = !contains(keys(aws_s3_object.site), "config.js") && contains(keys(aws_s3_object.site), "index.html") && contains(keys(aws_s3_object.site), "tag.jpg")
    error_message = "web/ is uploaded except config.js, which is rendered."
  }
  assert {
    condition = (
      aws_s3_object.site["index.html"].content_type == "text/html; charset=utf-8" &&
      aws_s3_object.site["index.html"].cache_control == "no-cache" &&
      aws_s3_object.site["tag.jpg"].content_type == "image/jpeg" &&
      aws_s3_object.site["vendor/leaflet/leaflet.js"].cache_control == "public, max-age=3600"
    )
    error_message = "Content types and caching per file."
  }
  assert {
    condition     = aws_lambda_function_url.api.authorization_type == "AWS_IAM"
    error_message = "The function URL must only accept CloudFront-signed requests."
  }
  assert {
    condition     = aws_ssm_parameter.telegram_token.value == "CHANGE_ME"
    error_message = "Terraform only ever writes the placeholder token."
  }
}

run "dns_in_route53" {
  command = apply
  variables {
    route53_zone_id = "Z0123456789ABCDEFGHIJ"
  }

  assert {
    condition     = length(aws_route53_record.site) == 2 && length(aws_route53_record.cert_validation) == 1
    error_message = "With a zone, Terraform creates A/AAAA aliases and the validation record."
  }
  assert {
    condition     = length(output.dns_records_to_add) == 0
    error_message = "Nothing to add by hand."
  }
}

run "rejects_lowercase_tag_key" {
  command = plan
  variables {
    tag_key = "cjprgkk7"
  }
  expect_failures = [var.tag_key]
}
