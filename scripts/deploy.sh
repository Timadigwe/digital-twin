#!/bin/bash
set -e

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
PROJECT_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"

ENVIRONMENT=${1:-dev}          # dev | test | prod
PROJECT_NAME=${2:-twin}

# Load twin/.env so OPENROUTER_API_KEY is available for Terraform (TF_VAR_openrouter_api_key)
if [ -f "$PROJECT_ROOT/.env" ]; then
  set -a
  # shellcheck disable=SC1091
  source "$PROJECT_ROOT/.env"
  set +a
fi
if [ -n "${OPENROUTER_API_KEY:-}" ] && [ -z "${TF_VAR_openrouter_api_key:-}" ]; then
  export TF_VAR_openrouter_api_key="$OPENROUTER_API_KEY"
fi

if [ -z "${TF_VAR_openrouter_api_key:-}" ]; then
  echo "Error: No OpenRouter API key for Terraform."
  echo "Set OPENROUTER_API_KEY in $PROJECT_ROOT/.env or export TF_VAR_openrouter_api_key."
  exit 1
fi

echo "🚀 Deploying ${PROJECT_NAME} to ${ENVIRONMENT}..."

# 1. Build Lambda package
cd "$PROJECT_ROOT"
echo "📦 Building Lambda package..."
(cd backend && uv run deploy.py)

# 2. Terraform workspace & apply
cd "$PROJECT_ROOT/terraform"
AWS_ACCOUNT_ID=$(aws sts get-caller-identity --query Account --output text)
# Keep in sync with terraform.tfvars `aws_region` and twin/.env DEFAULT_AWS_REGION
AWS_REGION=${DEFAULT_AWS_REGION:-us-west-2}
terraform init -input=false \
  -backend-config="bucket=twin-terraform-state-${AWS_ACCOUNT_ID}" \
  -backend-config="key=${ENVIRONMENT}/terraform.tfstate" \
  -backend-config="region=${AWS_REGION}" \
  -backend-config="dynamodb_table=twin-terraform-locks" \
  -backend-config="encrypt=true"

if ! terraform workspace list | grep -q "$ENVIRONMENT"; then
  terraform workspace new "$ENVIRONMENT"
else
  terraform workspace select "$ENVIRONMENT"
fi

# Use prod.tfvars for production environment (optional; merge with TF_VAR_*)
if [ "$ENVIRONMENT" = "prod" ] && [ -f prod.tfvars ]; then
  TF_APPLY_CMD=(terraform apply -var-file=prod.tfvars -var="project_name=$PROJECT_NAME" -var="environment=$ENVIRONMENT" -auto-approve)
else
  TF_APPLY_CMD=(terraform apply -var="project_name=$PROJECT_NAME" -var="environment=$ENVIRONMENT" -auto-approve)
fi

echo "🎯 Applying Terraform..."
"${TF_APPLY_CMD[@]}"

API_URL=$(terraform output -raw api_gateway_url)
FRONTEND_BUCKET=$(terraform output -raw s3_frontend_bucket)
S3_WEBSITE_URL=$(terraform output -raw s3_website_url)

# 3. Build + deploy frontend
cd "$PROJECT_ROOT/frontend"

# Create production environment file with API URL
echo "📝 Setting API URL for production..."
echo "NEXT_PUBLIC_API_URL=$API_URL" > .env.production

npm install
npm run build
aws s3 sync ./out "s3://$FRONTEND_BUCKET/" --delete
cd "$PROJECT_ROOT"

# 4. Final messages
echo -e "\n✅ Deployment complete!"
echo "🌐 S3 website URL : $S3_WEBSITE_URL"
echo "📡 API Gateway    : $API_URL"
