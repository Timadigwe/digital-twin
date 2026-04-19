variable "aws_region" {
  description = "AWS region for all resources (e.g. us-west-2)"
  type        = string
  default     = "us-west-2"
}

variable "project_name" {
  description = "Name prefix for all resources"
  type        = string
  validation {
    condition     = can(regex("^[a-z0-9-]+$", var.project_name))
    error_message = "Project name must contain only lowercase letters, numbers, and hyphens."
  }
}

variable "environment" {
  description = "Environment name (dev, test, prod)"
  type        = string
  validation {
    condition     = contains(["dev", "test", "prod"], var.environment)
    error_message = "Environment must be one of: dev, test, prod."
  }
}

variable "openrouter_api_key" {
  description = "OpenRouter API key for Lambda (set via TF_VAR_openrouter_api_key or a non-committed tfvars file)"
  type        = string
  sensitive   = true
}

variable "openrouter_base_url" {
  description = "OpenRouter OpenAI-compatible API base URL"
  type        = string
  default     = "https://openrouter.ai/api/v1"
}

variable "openrouter_model" {
  description = "OpenRouter model id, e.g. openai/gpt-4o-mini"
  type        = string
  default     = "openai/gpt-4o-mini"
}

variable "cors_additional_origins" {
  description = "Optional comma-separated extra origins for FastAPI CORS (e.g. http://localhost:3000 for local dev)"
  type        = string
  default     = ""
}

variable "lambda_timeout" {
  description = "Lambda function timeout in seconds"
  type        = number
  default     = 60
}

variable "api_throttle_burst_limit" {
  description = "API Gateway throttle burst limit"
  type        = number
  default     = 10
}

variable "api_throttle_rate_limit" {
  description = "API Gateway throttle rate limit"
  type        = number
  default     = 5
}
