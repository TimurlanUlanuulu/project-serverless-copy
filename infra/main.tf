terraform {
  backend "s3" {}
}

locals {
  project            = "memoapp"
  env                = "dev"
  name_prefix        = "${local.project}-${local.env}"
  
  backend_auth_zip   = "./../infra/backend-auth.zip"
  backend_public_zip = "./../infra/backend-public.zip"

  memo_routes = [
    "GET /memo",
    "POST /memo",
    "POST /memo/delete",
    "GET /memo/{proxy+}"
  ]
}

# ---------------- DynamoDB ----------------
resource "aws_dynamodb_table" "memotable" {
  name         = "${local.project}-table"
  billing_mode = "PAY_PER_REQUEST"
  hash_key     = "PK"
  range_key    = "SK"

  attribute {
    name = "PK"
    type = "S"
  }

  attribute {
    name = "SK"
    type = "S"
  }
}

# ---------------- IAM Role for Lambda ----------------
resource "aws_iam_role" "lambda_role" {
  name = "${local.project}.role"

  assume_role_policy = jsonencode({
    Version = "2012-10-17",
    Statement = [{
      Effect    = "Allow"
      Action    = "sts:AssumeRole"
      Principal = { Service = "lambda.amazonaws.com" }
    }]
  })
}

resource "aws_iam_role_policy_attachment" "lambda_basic" {
  role       = aws_iam_role.lambda_role.name
  policy_arn = "arn:aws:iam::aws:policy/service-role/AWSLambdaBasicExecutionRole"
}

data "aws_iam_policy_document" "ddb_access" {
  statement {
    effect = "Allow"
    actions = [
      "dynamodb:GetItem",
      "dynamodb:PutItem",
      "dynamodb:UpdateItem",
      "dynamodb:DeleteItem",
      "dynamodb:Query",
      "dynamodb:Scan"
    ]
    resources = [aws_dynamodb_table.memotable.arn]
  }
}

resource "aws_iam_policy" "ddb_access" {
  name   = "${local.project}-ddb-access"
  policy = data.aws_iam_policy_document.ddb_access.json
}

resource "aws_iam_role_policy_attachment" "attach_ddb" {
  role       = aws_iam_role.lambda_role.name
  policy_arn = aws_iam_policy.ddb_access.arn
}

# ---------------- Lambda Functions ----------------
# Automatically package backend-auth Lambda
data "archive_file" "backend_auth_zip" {
  type        = "zip"
  source_dir  = "${path.module}/../backend/dist"
  output_path = "${path.module}/../infra/backend-auth.zip"
}

# Automatically package backend-public Lambda
data "archive_file" "backend_public_zip" {
  type        = "zip"
  source_dir  = "${path.module}/../backend/dist"
  output_path = "${path.module}/../infra/backend-public.zip"
}

resource "aws_lambda_function" "backend_auth" {
  function_name = "${local.name_prefix}-backend-auth"
  role          = aws_iam_role.lambda_role.arn
  handler       = "dist/handler.handler"
  runtime       = "nodejs20.x"

  filename         = data.archive_file.backend_auth_zip.output_path
  source_code_hash = data.archive_file.backend_auth_zip.output_base64sha256

  environment {
    variables = {
      TABLE_NAME = aws_dynamodb_table.memotable.name
    }
  }
}

resource "aws_lambda_function" "backend_public" {
  function_name = "${local.name_prefix}-backend-public"
  role          = aws_iam_role.lambda_role.arn
  handler       = "dist/handler-public.handler"
  runtime       = "nodejs20.x"

  filename         = data.archive_file.backend_public_zip.output_path
  source_code_hash = data.archive_file.backend_public_zip.output_base64sha256

  environment {
    variables = {
      TABLE_NAME = aws_dynamodb_table.memotable.name
    }
  }
}

# ---------------- API Gateway (HTTP API v2) ----------------
resource "aws_apigatewayv2_api" "http_api" {
  name          = "${local.project}-httpapi"
  protocol_type = "HTTP"

  cors_configuration {
    allow_origins = ["*"]
    allow_methods = ["GET", "POST", "OPTIONS"]
    allow_headers = ["Content-Type", "Authorization"]
  }
}

# -------- PUBLIC --------
resource "aws_apigatewayv2_integration" "public_integration" {
  api_id                 = aws_apigatewayv2_api.http_api.id
  integration_type       = "AWS_PROXY"
  integration_method     = "POST"
  payload_format_version = "2.0"
  integration_uri        = aws_lambda_function.backend_public.invoke_arn
}

resource "aws_apigatewayv2_route" "public_stats" {
  api_id    = aws_apigatewayv2_api.http_api.id
  route_key = "GET /public/stats"
  target    = "integrations/${aws_apigatewayv2_integration.public_integration.id}"
}

resource "aws_lambda_permission" "allow_apigw_public" {
  statement_id  = "AllowExecutionFromAPIGatewayPublic"
  action        = "lambda:InvokeFunction"
  function_name = aws_lambda_function.backend_public.function_name
  principal     = "apigateway.amazonaws.com"
  source_arn    = "${aws_apigatewayv2_api.http_api.execution_arn}/*/*"
}

# -------- AUTH --------
resource "aws_apigatewayv2_integration" "auth_integration" {
  api_id                 = aws_apigatewayv2_api.http_api.id
  integration_type       = "AWS_PROXY"
  integration_method     = "POST"
  payload_format_version = "2.0"
  integration_uri        = aws_lambda_function.backend_auth.invoke_arn
}

# -------- MEMO ROUTES (with Cognito authorizer) --------
resource "aws_apigatewayv2_route" "memo_get" {
  api_id        = aws_apigatewayv2_api.http_api.id
  route_key     = "GET /memo"
  target        = "integrations/${aws_apigatewayv2_integration.auth_integration.id}"
  authorizer_id = aws_apigatewayv2_authorizer.cognito.id
}

resource "aws_apigatewayv2_route" "memo_post" {
  api_id        = aws_apigatewayv2_api.http_api.id
  route_key     = "POST /memo"
  target        = "integrations/${aws_apigatewayv2_integration.auth_integration.id}"
  authorizer_id = aws_apigatewayv2_authorizer.cognito.id
}

resource "aws_apigatewayv2_route" "memo_delete" {
  api_id        = aws_apigatewayv2_api.http_api.id
  route_key     = "POST /memo/delete"
  target        = "integrations/${aws_apigatewayv2_integration.auth_integration.id}"
  authorizer_id = aws_apigatewayv2_authorizer.cognito.id
}

resource "aws_apigatewayv2_route" "memo_proxy" {
  api_id        = aws_apigatewayv2_api.http_api.id
  route_key     = "GET /memo/{proxy+}"
  target        = "integrations/${aws_apigatewayv2_integration.auth_integration.id}"
  authorizer_id = aws_apigatewayv2_authorizer.cognito.id
}

resource "aws_lambda_permission" "allow_apigw_auth" {
  statement_id  = "AllowExecutionFromAPIGatewayAuth"
  action        = "lambda:InvokeFunction"
  function_name = aws_lambda_function.backend_auth.function_name
  principal     = "apigateway.amazonaws.com"
  source_arn    = "${aws_apigatewayv2_api.http_api.execution_arn}/*/*"
}

# -------- Stage --------
resource "aws_apigatewayv2_stage" "default" {
  api_id      = aws_apigatewayv2_api.http_api.id
  name        = "$default"
  auto_deploy = true
}

# ---------------- Cognito ----------------
resource "aws_cognito_user_pool" "this" {
  name = "${local.name_prefix}-user-pool"

  username_attributes      = ["email"]
  auto_verified_attributes = ["email"]

  password_policy {
    minimum_length    = 8
    require_lowercase = true
    require_numbers   = true
    require_symbols   = false
    require_uppercase = true
  }
}

resource "aws_cognito_user_pool_client" "this" {
  name         = "${local.name_prefix}-user-pool-client"
  user_pool_id = aws_cognito_user_pool.this.id

  generate_secret = false

  explicit_auth_flows = [
    "ALLOW_USER_PASSWORD_AUTH",
    "ALLOW_USER_SRP_AUTH",
    "ALLOW_REFRESH_TOKEN_AUTH"
  ]

  prevent_user_existence_errors = "ENABLED"
}

resource "aws_apigatewayv2_authorizer" "cognito" {
  api_id           = aws_apigatewayv2_api.http_api.id
  name             = "${local.name_prefix}-cognito-auth"
  authorizer_type  = "JWT"
  identity_sources = ["$request.header.Authorization"]

  jwt_configuration {
    audience = [aws_cognito_user_pool_client.this.id]
    issuer   = "https://${aws_cognito_user_pool.this.endpoint}"
  }
}

# ---------------- S3 + CloudFront ----------------
resource "aws_s3_bucket" "frontend" {
  bucket        = "${local.name_prefix}-frontend"
  force_destroy = true
}

resource "aws_s3_bucket_ownership_controls" "frontend" {
  bucket = aws_s3_bucket.frontend.id
  rule {
    object_ownership = "BucketOwnerEnforced"
  }
}

resource "aws_s3_bucket_public_access_block" "frontend" {
  bucket                  = aws_s3_bucket.frontend.id
  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

resource "aws_cloudfront_origin_access_identity" "frontend" {
  comment = "OAI for ${local.name_prefix}-frontend"
}

resource "aws_s3_bucket_policy" "frontend" {
  bucket = aws_s3_bucket.frontend.id
  policy = jsonencode({
    Version = "2012-10-17",
    Statement = [{
      Effect = "Allow"
      Principal = {
        AWS = aws_cloudfront_origin_access_identity.frontend.iam_arn
      }
      Action   = "s3:GetObject"
      Resource = "${aws_s3_bucket.frontend.arn}/*"
    }]
  })
}

resource "aws_cloudfront_distribution" "frontend" {
  enabled             = true
  default_root_object = "index.html"

  origin {
    domain_name = aws_s3_bucket.frontend.bucket_regional_domain_name
    origin_id   = "s3-frontend-origin"

    s3_origin_config {
      origin_access_identity = aws_cloudfront_origin_access_identity.frontend.cloudfront_access_identity_path
    }
  }

  default_cache_behavior {
    allowed_methods  = ["GET", "HEAD", "OPTIONS"]
    cached_methods   = ["GET", "HEAD"]
    target_origin_id = "s3-frontend-origin"

    forwarded_values {
      query_string = false
      cookies {
        forward = "none"
      }
    }

    viewer_protocol_policy = "redirect-to-https"
  }

  restrictions {
    geo_restriction {
      restriction_type = "none"
    }
  }

  viewer_certificate {
    cloudfront_default_certificate = true
  }
}
