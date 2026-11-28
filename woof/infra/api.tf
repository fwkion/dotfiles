# ---------------------------------------------------------------------------
# Telegram bot token: a SecureString parameter that Terraform creates with a
# placeholder and never reads or overwrites, so the token stays out of
# Terraform state and this repo. Set it once after the first apply (see the
# set_telegram_token_command output). The Lambda reads it at cold start.

resource "aws_ssm_parameter" "telegram_token" {
  name        = "/${var.name_prefix}/telegram-bot-token"
  description = "Telegram bot token for ${var.name_prefix} notifications"
  type        = "SecureString"
  value       = "CHANGE_ME"

  lifecycle {
    ignore_changes = [value]
  }
}

# ---------------------------------------------------------------------------
# Lambda: api/ zipped as-is (no dependencies; the AWS SDK comes with the
# runtime).

data "archive_file" "api" {
  type        = "zip"
  source_dir  = "${path.module}/../api"
  output_path = "${path.module}/.build/api.zip"
}

resource "aws_cloudwatch_log_group" "api" {
  name              = "/aws/lambda/${var.name_prefix}-api"
  retention_in_days = var.log_retention_days
}

resource "aws_iam_role" "api" {
  name = "${var.name_prefix}-api"
  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Principal = { Service = "lambda.amazonaws.com" }
      Action    = "sts:AssumeRole"
    }]
  })
}

resource "aws_iam_role_policy" "api" {
  name = "${var.name_prefix}-api"
  role = aws_iam_role.api.id
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Sid      = "Logs"
        Effect   = "Allow"
        Action   = ["logs:CreateLogStream", "logs:PutLogEvents"]
        Resource = "${aws_cloudwatch_log_group.api.arn}:*"
      },
      {
        Sid      = "Records"
        Effect   = "Allow"
        Action   = ["dynamodb:PutItem", "dynamodb:UpdateItem"]
        Resource = aws_dynamodb_table.events.arn
      },
      {
        Sid      = "TelegramToken"
        Effect   = "Allow"
        Action   = "ssm:GetParameter"
        Resource = aws_ssm_parameter.telegram_token.arn
      },
      {
        Sid      = "DecryptTokenViaSsm"
        Effect   = "Allow"
        Action   = "kms:Decrypt"
        Resource = "*"
        Condition = {
          StringEquals = { "kms:ViaService" = "ssm.${var.region}.amazonaws.com" }
        }
      },
    ]
  })
}

resource "aws_lambda_function" "api" {
  function_name    = "${var.name_prefix}-api"
  role             = aws_iam_role.api.arn
  runtime          = var.lambda_runtime
  handler          = "handler.handler"
  architectures    = ["arm64"]
  memory_size      = 256
  timeout          = 10 # waits for Telegram before answering
  filename         = data.archive_file.api.output_path
  source_code_hash = data.archive_file.api.output_base64sha256

  reserved_concurrent_executions = var.lambda_reserved_concurrency

  environment {
    variables = merge(
      {
        TABLE_NAME               = aws_dynamodb_table.events.name
        TAG_KEY                  = var.tag_key
        TELEGRAM_CHAT_IDS        = var.telegram_chat_ids
        TELEGRAM_BOT_TOKEN_PARAM = aws_ssm_parameter.telegram_token.name
        DOG_NAME                 = var.dog_name
        DISPLAY_TZ               = var.display_tz
      },
      var.w3w_api_key == "" ? {} : { W3W_API_KEY = var.w3w_api_key },
    )
  }

  depends_on = [aws_cloudwatch_log_group.api, aws_iam_role_policy.api]
}

# Function URL that only CloudFront can call: AWS_IAM auth plus the origin
# access control in cdn.tf, which signs every request. Called directly, it
# answers 403, so nothing can skip the edge tag check.
resource "aws_lambda_function_url" "api" {
  function_name      = aws_lambda_function.api.function_name
  authorization_type = "AWS_IAM"
}

resource "aws_lambda_permission" "cloudfront_url" {
  statement_id           = "AllowCloudFrontInvokeFunctionUrl"
  action                 = "lambda:InvokeFunctionUrl"
  function_name          = aws_lambda_function.api.function_name
  principal              = "cloudfront.amazonaws.com"
  source_arn             = aws_cloudfront_distribution.site.arn
  function_url_auth_type = "AWS_IAM"
}

# Function URLs also need lambda:InvokeFunction for the caller.
resource "aws_lambda_permission" "cloudfront_invoke" {
  statement_id  = "AllowCloudFrontInvokeFunction"
  action        = "lambda:InvokeFunction"
  function_name = aws_lambda_function.api.function_name
  principal     = "cloudfront.amazonaws.com"
  source_arn    = aws_cloudfront_distribution.site.arn
}
