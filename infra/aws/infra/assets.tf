variable "github_user_id" {
  type        = string
  default     = "90160941"
  description = "Immutable numeric GitHub user ID allowed to fetch private assets."
}

variable "github_login" {
  type        = string
  default     = "and-rs"
  description = "GitHub login allowed to fetch private assets."
}

variable "assets_reserved_concurrency" {
  type        = number
  default     = null
  description = "Optional hard concurrency cap for the assets auth Lambda (requires account unreserved concurrency >= 10)."
}

resource "aws_s3_bucket" "assets" {
  bucket = "${local.prefix}-assets"

  lifecycle {
    prevent_destroy = true
  }
}

resource "aws_s3_bucket_public_access_block" "assets" {
  bucket                  = aws_s3_bucket.assets.id
  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

resource "aws_s3_bucket_server_side_encryption_configuration" "assets" {
  bucket = aws_s3_bucket.assets.id
  rule {
    apply_server_side_encryption_by_default { sse_algorithm = "AES256" }
  }
}

resource "aws_s3_bucket_versioning" "assets" {
  bucket = aws_s3_bucket.assets.id
  versioning_configuration {
    status = "Enabled"
  }
}

resource "aws_s3_bucket_policy" "assets_tls_only" {
  bucket = aws_s3_bucket.assets.id
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Sid       = "DenyInsecureTransport"
        Effect    = "Deny"
        Principal = "*"
        Action    = "s3:*"
        Resource = [
          aws_s3_bucket.assets.arn,
          "${aws_s3_bucket.assets.arn}/*",
        ]
        Condition = {
          Bool = { "aws:SecureTransport" = "false" }
        }
      }
    ]
  })
}

resource "aws_cloudwatch_log_group" "assets" {
  name              = "/aws/lambda/${var.name}-assets"
  retention_in_days = 14
}

resource "aws_iam_role" "assets_lambda" {
  name = "${var.name}-assets"
  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect    = "Allow"
        Principal = { Service = "lambda.amazonaws.com" }
        Action    = "sts:AssumeRole"
      }
    ]
  })
}

resource "aws_iam_role_policy" "assets_lambda" {
  role = aws_iam_role.assets_lambda.id
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect   = "Allow"
        Action   = ["s3:GetObject"]
        Resource = ["${aws_s3_bucket.assets.arn}/fonts/*"]
      },
      {
        Effect   = "Allow"
        Action   = ["logs:CreateLogStream", "logs:PutLogEvents"]
        Resource = ["${aws_cloudwatch_log_group.assets.arn}:*"]
      }
    ]
  })
}

data "archive_file" "assets_lambda" {
  type        = "zip"
  source_file = "${path.module}/../lambda/assets_auth.py"
  output_path = "${path.module}/.terraform/assets_auth.zip"
}

resource "aws_lambda_function" "assets" {
  function_name                  = "${var.name}-assets"
  role                           = aws_iam_role.assets_lambda.arn
  runtime                        = "python3.13"
  architectures                  = ["arm64"]
  handler                        = "assets_auth.handler"
  filename                       = data.archive_file.assets_lambda.output_path
  source_code_hash               = data.archive_file.assets_lambda.output_base64sha256
  memory_size                    = 128
  timeout                        = 10
  reserved_concurrent_executions = var.assets_reserved_concurrency

  environment {
    variables = {
      ASSETS_BUCKET          = aws_s3_bucket.assets.bucket
      ALLOWED_GITHUB_USER_ID = var.github_user_id
      ALLOWED_GITHUB_LOGIN   = var.github_login
      REQUIRED_GITHUB_SCOPE  = "repo"
      PRESIGN_TTL_SECONDS    = "60"
    }
  }

  depends_on = [
    aws_cloudwatch_log_group.assets,
    aws_iam_role_policy.assets_lambda,
  ]
}

resource "aws_lambda_function_url" "assets" {
  function_name      = aws_lambda_function.assets.function_name
  authorization_type = "NONE"
}

# AWS requires both InvokeFunctionUrl (added by aws_lambda_function_url) and
# InvokeFunction for public Function URLs.
resource "aws_lambda_permission" "assets_url_invoke" {
  statement_id  = "FunctionURLAllowPublicInvoke"
  action        = "lambda:InvokeFunction"
  function_name = aws_lambda_function.assets.function_name
  principal     = "*"
}

output "assets_bucket" {
  value = aws_s3_bucket.assets.bucket
}

output "assets_url" {
  value = trimsuffix(aws_lambda_function_url.assets.function_url, "/")
}
