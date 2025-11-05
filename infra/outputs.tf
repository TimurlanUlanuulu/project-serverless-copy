output "dynamodb_table_name" {
  value = aws_dynamodb_table.memotable.name
}

output "lambda_backend_auth" {
  value = aws_lambda_function.backend_auth.function_name
}

output "lambda_backend_public" {
  value = aws_lambda_function.backend_public.function_name
}

output "http_api_endpoint" {
  value = aws_apigatewayv2_api.http_api.api_endpoint
}

output "cognito_user_pool_id" {
  value = aws_cognito_user_pool.this.id
}

output "cognito_user_pool_client_id" {
  value = aws_cognito_user_pool_client.this.id
}

output "frontend_bucket" {
  value = aws_s3_bucket.frontend.bucket
}

output "frontend_cloudfront_url" {
  value = aws_cloudfront_distribution.frontend.domain_name
}

output "cloudfront_distribution_id" {
  value = aws_cloudfront_distribution.frontend.id
}