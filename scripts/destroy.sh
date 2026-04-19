#!/bin/bash
set -e

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
PROJECT_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"

# Check if environment parameter is provided
if [ $# -eq 0 ]; then
  echo "❌ Error: Environment parameter is required"
  echo "Usage: $0 <environment> [project_name]"
  echo "Example: $0 dev"
  echo "Available environments: dev, test, prod"
  exit 1
fi

ENVIRONMENT=$1
PROJECT_NAME=${2:-twin}

# Same as deploy.sh: Terraform needs openrouter_api_key even for destroy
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
  echo "❌ Error: Terraform needs TF_VAR_openrouter_api_key (same as deploy)."
  echo "Set OPENROUTER_API_KEY in $PROJECT_ROOT/.env or export TF_VAR_openrouter_api_key."
  exit 1
fi

echo "🗑️ Preparing to destroy ${PROJECT_NAME}-${ENVIRONMENT} infrastructure..."

cd "$PROJECT_ROOT/terraform"


# Get AWS Account ID and Region for backend configuration
AWS_ACCOUNT_ID=$(aws sts get-caller-identity --query Account --output text)
# Keep in sync with terraform.tfvars `aws_region` and twin/.env DEFAULT_AWS_REGION
AWS_REGION=${DEFAULT_AWS_REGION:-us-west-2}

# Initialize terraform with S3 backend
echo "🔧 Initializing Terraform with S3 backend..."
terraform init -input=false \
  -backend-config="bucket=twin-terraform-state-${AWS_ACCOUNT_ID}" \
  -backend-config="key=${ENVIRONMENT}/terraform.tfstate" \
  -backend-config="region=${AWS_REGION}" \
  -backend-config="dynamodb_table=twin-terraform-locks" \
  -backend-config="encrypt=true"

# Check if workspace exists (last column is the name: "  dev" or "* dev")
if ! terraform workspace list | awk "NF {print \$NF}" | grep -qx "$ENVIRONMENT"; then
  echo "❌ Error: Workspace '$ENVIRONMENT' does not exist"
  echo "Available workspaces:"
  terraform workspace list
  exit 1
fi

terraform workspace select "$ENVIRONMENT"

echo "📦 Emptying S3 buckets..."

AWS_ACCOUNT_ID=$(aws sts get-caller-identity --query Account --output text)

FRONTEND_BUCKET="${PROJECT_NAME}-${ENVIRONMENT}-frontend-${AWS_ACCOUNT_ID}"
MEMORY_BUCKET="${PROJECT_NAME}-${ENVIRONMENT}-memory-${AWS_ACCOUNT_ID}"

if aws s3 ls "s3://$FRONTEND_BUCKET" 2>/dev/null; then
  echo "  Emptying $FRONTEND_BUCKET..."
  aws s3 rm "s3://$FRONTEND_BUCKET" --recursive
else
  echo "  Frontend bucket not found or already empty"
fi

if aws s3 ls "s3://$MEMORY_BUCKET" 2>/dev/null; then
  echo "  Emptying $MEMORY_BUCKET..."
  aws s3 rm "s3://$MEMORY_BUCKET" --recursive
else
  echo "  Memory bucket not found or already empty"
fi

echo "🔥 Running terraform destroy..."

# Create a dummy lambda zip if it doesn't exist (needed for destroy in GitHub Actions)
if [ ! -f "../backend/lambda-deployment.zip" ]; then
    echo "Creating dummy lambda package for destroy operation..."
    echo "dummy" | zip ../backend/lambda-deployment.zip -
fi

if [ "$ENVIRONMENT" = "prod" ] && [ -f prod.tfvars ]; then
  terraform destroy -var-file=prod.tfvars -var="project_name=$PROJECT_NAME" -var="environment=$ENVIRONMENT" -auto-approve
else
  terraform destroy -var="project_name=$PROJECT_NAME" -var="environment=$ENVIRONMENT" -auto-approve
fi

echo "✅ Infrastructure for ${ENVIRONMENT} has been destroyed!"
echo ""
echo "💡 To remove the workspace completely, run:"
echo "   cd $PROJECT_ROOT/terraform && terraform workspace select default && terraform workspace delete $ENVIRONMENT"
