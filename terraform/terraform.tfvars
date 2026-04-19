project_name = "twin"
environment  = "dev"
# Provider region; must match ../.env DEFAULT_AWS_REGION and S3 backend bucket region (see scripts/deploy.sh init)
aws_region   = "us-west-2"

# OpenRouter API key: set OPENROUTER_API_KEY in ../.env (scripts/deploy.sh maps it to TF_VAR_openrouter_api_key), or export TF_VAR_openrouter_api_key when running terraform manually.
openrouter_base_url     = "https://openrouter.ai/api/v1"
openrouter_model        = "openai/gpt-4o-mini"
cors_additional_origins = "http://localhost:3000"

lambda_timeout           = 60
api_throttle_burst_limit = 10
api_throttle_rate_limit  = 5
