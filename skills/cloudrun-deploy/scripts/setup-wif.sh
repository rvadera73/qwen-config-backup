#!/bin/bash
# Setup Workload Identity Federation for GitHub Actions
# This eliminates the need for service account keys in GitHub secrets

set -euo pipefail

# Colors
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
CYAN='\033[0;36m'
NC='\033[0m'

log_info() { echo -e "${BLUE}[INFO]${NC} $1"; }
log_success() { echo -e "${GREEN}[✓]${NC} $1"; }
log_warning() { echo -e "${YELLOW}[!]${NC} $1"; }
log_error() { echo -e "${RED}[✗]${NC} $1"; }
log_tip() { echo -e "${CYAN}[TIP]${NC} $1"; }

# Configuration
GITHUB_ORG="rvadera73"
GITHUB_REPO="IACP-2.1"
WORKLOAD_POOL_NAME="github-actions-pool"
WORKLOAD_PROVIDER_NAME="github-provider"
SERVICE_ACCOUNT_NAME="cloudrun-deployer"

# Get project from gcloud config
PROJECT=$(gcloud config get-value project 2>/dev/null)
if [[ -z "$PROJECT" ]]; then
    log_error "No GCP project configured. Run: gcloud config set project YOUR_PROJECT"
    exit 1
fi

log_info "Setting up Workload Identity Federation for:"
echo "  Project: $PROJECT"
echo "  GitHub Org: $GITHUB_ORG"
echo "  GitHub Repo: $GITHUB_REPO"
echo ""

# Step 1: Enable required APIs
log_info "Step 1: Enabling required APIs..."
gcloud services enable iam.googleapis.com cloudresourcemanager.googleapis.com --project="$PROJECT" --quiet
log_success "APIs enabled"

# Step 2: Create Workload Identity Pool
log_info "Step 2: Creating Workload Identity Pool..."
if gcloud iam workload-identity-pools describe "$WORKLOAD_POOL_NAME" --project="$PROJECT" &>/dev/null; then
    log_success "Pool '$WORKLOAD_POOL_NAME' already exists"
else
    gcloud iam workload-identity-pools create "$WORKLOAD_POOL_NAME" \
        --project="$PROJECT" \
        --display-name="GitHub Actions Pool" \
        --description="Workload identity pool for GitHub Actions deployments"
    log_success "Pool '$WORKLOAD_POOL_NAME' created"
fi

# Step 3: Create Workload Identity Provider
log_info "Step 3: Creating Workload Identity Provider..."
if gcloud iam workload-identity-pools providers describe "$WORKLOAD_PROVIDER_NAME" \
    --project="$PROJECT" \
    --workload-identity-pool="$WORKLOAD_POOL_NAME" &>/dev/null; then
    log_success "Provider '$WORKLOAD_PROVIDER_NAME' already exists"
else
    gcloud iam workload-identity-pools providers create-oidc "$WORKLOAD_PROVIDER_NAME" \
        --project="$PROJECT" \
        --workload-identity-pool="$WORKLOAD_POOL_NAME" \
        --display-name="GitHub Provider" \
        --attribute-mapping="google.subject=assertion.sub,attribute.actor=assertion.actor,attribute.repository=assertion.repository" \
        --issuer-uri="https://token.actions.githubusercontent.com"
    log_success "Provider '$WORKLOAD_PROVIDER_NAME' created"
fi

# Step 4: Create or get Service Account
log_info "Step 4: Setting up Service Account..."
SERVICE_ACCOUNT="${SERVICE_ACCOUNT_NAME}@${PROJECT}.iam.gserviceaccount.com"

if gcloud iam service-accounts describe "$SERVICE_ACCOUNT" --project="$PROJECT" &>/dev/null; then
    log_success "Service account '$SERVICE_ACCOUNT' already exists"
else
    gcloud iam service-accounts create "$SERVICE_ACCOUNT_NAME" \
        --project="$PROJECT" \
        --display-name="Cloud Run Deployer"
    log_success "Service account '$SERVICE_ACCOUNT' created"
fi

# Step 5: Grant IAM roles to Service Account
log_info "Step 5: Granting IAM roles..."

ROLES=(
    "roles/run.admin"
    "roles/artifactregistry.admin"
    "roles/iam.serviceAccountUser"
    "roles/logging.logWriter"
)

for role in "${ROLES[@]}"; do
    gcloud projects add-iam-policy-binding "$PROJECT" \
        --member="serviceAccount:$SERVICE_ACCOUNT" \
        --role="$role" \
        --quiet &>/dev/null || true
done
log_success "IAM roles granted"

# Step 6: Allow GitHub Actions to impersonate the Service Account
log_info "Step 6: Configuring workload identity binding..."

# Create IAM policy binding for the workload identity
gcloud iam service-accounts add-iam-policy-binding "$SERVICE_ACCOUNT" \
    --project="$PROJECT" \
    --role="roles/iam.workloadIdentityUser" \
    --member="principalSet://iam.googleapis.com/projects/$(gcloud projects describe "$PROJECT" --format="value(projectNumber)")/locations/global/workloadIdentityPools/$WORKLOAD_POOL_NAME/attribute.repository/$GITHUB_ORG/$GITHUB_REPO" \
    --quiet

log_success "Workload identity binding configured"

# Step 7: Generate workflow file with WIF configuration
log_info "Step 7: Generating GitHub Actions workflow..."

WORKFLOW_DIR=".github/workflows"
WORKFLOW_FILE="$WORKFLOW_DIR/deploy-cloudrun-wif.yml"

if [[ ! -d "$WORKFLOW_DIR" ]]; then
    mkdir -p "$WORKFLOW_DIR"
fi

# Get project number for WIF configuration
PROJECT_NUMBER=$(gcloud projects describe "$PROJECT" --format="value(projectNumber)")
LOCATION="global"

cat > "$WORKFLOW_FILE" << EOF
# Cloud Run Deployment with Workload Identity Federation
# NO SECRETS REQUIRED! Authentication via OIDC
#
# Generated: $(date)
# Project: $PROJECT
# Service Account: $SERVICE_ACCOUNT

name: Deploy to Cloud Run (WIF)

on:
  push:
    branches:
      - main
  workflow_dispatch:

env:
  SERVICE_NAME: iacp-2-1
  REGION: us-central1
  PROJECT_ID: $PROJECT
  GAR_REPO_NAME: iacp-2-0-repo
  NODE_VERSION: '20'
  
  # Workload Identity Configuration
  WORKLOAD_IDENTITY_PROVIDER: projects/${PROJECT_NUMBER}/locations/${LOCATION}/workloadIdentityPools/${WORKLOAD_POOL_NAME}/providers/${WORKLOAD_PROVIDER_NAME}
  SERVICE_ACCOUNT: ${SERVICE_ACCOUNT}

jobs:
  validate:
    name: Validate Configuration
    runs-on: ubuntu-latest
    outputs:
      service_name_lower: \${{ steps.validate.outputs.service_name_lower }}
      image_uri: \${{ steps.validate.outputs.image_uri }}
    steps:
      - name: Checkout code
        uses: actions/checkout@v4

      - name: Validate service name
        id: validate
        run: |
          SERVICE_NAME="\${{ env.SERVICE_NAME }}"
          SERVICE_NAME_LOWER=\$(echo "\$SERVICE_NAME" | tr '[:upper:]' '[:lower:]')
          
          if [[ "\$SERVICE_NAME" != "\$SERVICE_NAME_LOWER" ]]; then
            echo "::error::SERVICE_NAME must be lowercase! '\$SERVICE_NAME' should be '\$SERVICE_NAME_LOWER'"
            exit 1
          fi
          
          if [[ ! "\$SERVICE_NAME_LOWER" =~ ^[a-z][a-z0-9-]{0,62}\$ ]]; then
            echo "::error::SERVICE_NAME format invalid"
            exit 1
          fi
          
          echo "service_name_lower=\$SERVICE_NAME_LOWER" >> \$GITHUB_OUTPUT
          
          SHA="\${{ github.sha }}"
          IMAGE_URI="\${{ env.REGION }}-docker.pkg.dev/\${{ env.PROJECT_ID }}/\${{ env.GAR_REPO_NAME }}/\$SERVICE_NAME_LOWER:\$SHA"
          echo "image_uri=\$IMAGE_URI" >> \$GITHUB_OUTPUT
          
          echo "✓ Service name: \$SERVICE_NAME_LOWER"
          echo "✓ Image URI: \$IMAGE_URI"

  build:
    name: Build Application
    runs-on: ubuntu-latest
    needs: validate
    outputs:
      image_uri: \${{ steps.build.outputs.image }}
    steps:
      - name: Checkout code
        uses: actions/checkout@v4

      - name: Setup Node.js
        uses: actions/setup-node@v4
        with:
          node-version: \${{ env.NODE_VERSION }}
          cache: 'npm'

      - name: Install dependencies
        run: npm ci

      - name: Build application
        run: npm run build

      # 🔐 Authenticate using Workload Identity Federation (NO SECRETS!)
      - name: Authenticate to Google Cloud
        id: auth
        uses: google-github-actions/auth@v2
        with:
          workload_identity_provider: \${{ env.WORKLOAD_IDENTITY_PROVIDER }}
          service_account: \${{ env.SERVICE_ACCOUNT }}

      - name: Setup Cloud SDK
        uses: google-github-actions/setup-gcloud@v2

      - name: Configure Docker for Artifact Registry
        run: gcloud auth configure-docker \${{ env.REGION }}-docker.pkg.dev

      - name: Build and Push Docker Image
        id: build
        run: |
          IMAGE_URI="\${{ needs.validate.outputs.image_uri }}"
          docker build --tag "\$IMAGE_URI" .
          docker push "\$IMAGE_URI"
          echo "image=\$IMAGE_URI" >> \$GITHUB_OUTPUT

  deploy:
    name: Deploy to Cloud Run
    runs-on: ubuntu-latest
    needs: [validate, build]
    outputs:
      url: \${{ steps.deploy.outputs.url }}
    steps:
      # 🔐 Authenticate using Workload Identity Federation (NO SECRETS!)
      - name: Authenticate to Google Cloud
        id: auth
        uses: google-github-actions/auth@v2
        with:
          workload_identity_provider: \${{ env.WORKLOAD_IDENTITY_PROVIDER }}
          service_account: \${{ env.SERVICE_ACCOUNT }}

      - name: Setup Cloud SDK
        uses: google-github-actions/setup-gcloud@v2

      - name: Deploy to Cloud Run
        id: deploy
        uses: google-github-actions/deploy-cloudrun@v2
        with:
          service: \${{ needs.validate.outputs.service_name_lower }}
          region: \${{ env.REGION }}
          image: \${{ needs.build.outputs.image_uri }}
          flags: |
            --allow-unauthenticated
            --memory=512Mi
            --cpu=1
            --concurrency=80
            --timeout=300
            --min-instances=0
            --max-instances=5
            --startup-timeout=10

      - name: Show deployment info
        run: |
          echo "=========================================="
          echo "✅ Deployment Successful!"
          echo "=========================================="
          echo "Service: \${{ needs.validate.outputs.service_name_lower }}"
          echo "Region: \${{ env.REGION }}"
          echo "URL: \${{ steps.deploy.outputs.url }}"
          echo "=========================================="

  summary:
    name: Deployment Summary
    runs-on: ubuntu-latest
    needs: deploy
    if: always()
    steps:
      - name: Write Summary
        run: |
          if [[ "\${{ needs.deploy.result }}" == "success" ]]; then
            cat >> \$GITHUB_STEP_SUMMARY << SUMMARY
          ### ✅ Deployment Successful

          | Property | Value |
          |----------|-------|
          | Service | \`\${{ needs.deploy.outputs.service }}\` |
          | URL | \${{ needs.deploy.outputs.url }} |
          | Region | \${{ env.REGION }} |
          | Project | \${{ env.PROJECT_ID }} |
          SUMMARY
          else
            cat >> \$GITHUB_STEP_SUMMARY << SUMMARY
          ### ❌ Deployment Failed

          Check the workflow logs for details.
          SUMMARY
          fi
EOF

log_success "Workflow created: $WORKFLOW_FILE"

# Summary
echo ""
log_success "=== Workload Identity Federation Setup Complete! ==="
echo ""
echo "Configuration:"
echo "  Pool: $WORKLOAD_POOL_NAME"
echo "  Provider: $WORKLOAD_PROVIDER_NAME"
echo "  Service Account: $SERVICE_ACCOUNT"
echo "  Workflow: $WORKFLOW_FILE"
echo ""
log_tip "Next steps:"
echo "  1. Review the generated workflow: $WORKFLOW_FILE"
echo "  2. Commit and push to trigger deployment"
echo "  3. NO secrets needed in GitHub!"
echo ""
log_tip "To use for other repos, update GITHUB_REPO variable and re-run"
