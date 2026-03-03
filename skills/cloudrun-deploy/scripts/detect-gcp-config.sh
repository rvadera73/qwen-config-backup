#!/bin/bash
# GCP Configuration Auto-Detection Script
# Detects project ID, region, and existing Cloud Run services from local gcloud config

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

# Output file for detected config
OUTPUT_FILE=""
DETECTED_CONFIG=()

# Check if gcloud is installed
check_gcloud() {
    if ! command -v gcloud &> /dev/null; then
        log_error "gcloud CLI not found"
        log_tip "Install: https://cloud.google.com/sdk/docs/install"
        return 1
    fi
    log_success "gcloud CLI found: $(gcloud --version | head -1)"
}

# Get default project from gcloud config
get_project() {
    local project=$(gcloud config get-value project 2>/dev/null)
    if [[ -n "$project" ]]; then
        log_success "Project ID: $project"
        DETECTED_CONFIG+=("GCP_PROJECT_ID=$project")
        return 0
    fi
    log_warning "No default project set in gcloud config"
    return 1
}

# Get default region from gcloud config
get_region() {
    local region=$(gcloud config get-value run/region 2>/dev/null)
    if [[ -n "$region" ]]; then
        log_success "Region: $region"
        DETECTED_CONFIG+=("GCP_REGION=$region")
        return 0
    fi
    
    # Try general region config
    region=$(gcloud config get-value compute/region 2>/dev/null)
    if [[ -n "$region" ]]; then
        log_success "Region (from compute/region): $region"
        DETECTED_CONFIG+=("GCP_REGION=$region")
        return 0
    fi
    
    log_warning "No default region set in gcloud config"
    return 1
}

# List existing Cloud Run services
list_services() {
    local project=$(gcloud config get-value project 2>/dev/null)
    local region=$(gcloud config get-value run/region 2>/dev/null || gcloud config get-value compute/region 2>/dev/null)
    
    if [[ -z "$project" || -z "$region" ]]; then
        log_warning "Cannot list services: missing project or region"
        return 1
    fi
    
    log_info "Listing Cloud Run services in $region..."
    
    local services=$(gcloud run services list --project="$project" --region="$region" --format="table(name,location,url)" 2>/dev/null)
    
    if [[ -n "$services" ]]; then
        echo ""
        echo "$services"
        echo ""
        return 0
    fi
    
    log_warning "No services found or unable to list"
    return 1
}

# Find existing Artifact Registry repositories
find_artifact_repos() {
    local project=$(gcloud config get-value project 2>/dev/null)
    
    if [[ -z "$project" ]]; then
        return 1
    fi
    
    log_info "Finding Artifact Registry repositories..."
    
    local repos=$(gcloud artifacts repositories list --project="$project" --format="table(name,location,mode)" 2>/dev/null)
    
    if [[ -n "$repos" ]]; then
        echo ""
        echo "$repos"
        echo ""
        
        # Extract first docker repository
        local docker_repo=$(gcloud artifacts repositories list --project="$project" --filter="mode:DOCKER" --format="value(name)" 2>/dev/null | head -1)
        if [[ -n "$docker_repo" ]]; then
            log_success "Found Docker repository: $docker_repo"
            DETECTED_CONFIG+=("GAR_REPO_NAME=$docker_repo")
            return 0
        fi
    fi
    
    log_warning "No Artifact Registry repositories found"
    return 1
}

# Get service account email
get_service_account() {
    local email=$(gcloud config get-value account 2>/dev/null)
    if [[ -n "$email" ]]; then
        log_success "Active account: $email"
        return 0
    fi
    log_warning "No active account found"
    return 1
}

# Check for existing service account keys
check_sa_keys() {
    local project=$(gcloud config get-value project 2>/dev/null)
    local key_file="$HOME/.config/gcloud/service-account-key.json"
    
    if [[ -f "$key_file" ]]; then
        log_success "Found existing service account key: $key_file"
        DETECTED_CONFIG+=("GCP_SA_KEY_FILE=$key_file")
        return 0
    fi
    
    log_info "No existing service account key found at $key_file"
    log_tip "To create one: gcloud iam service-accounts keys create $key_file --iam-account=SERVICE_ACCOUNT_EMAIL"
    return 1
}

# Detect existing Cloud Run deployment from similar project
detect_similar_services() {
    local project=$(gcloud config get-value project 2>/dev/null)
    
    if [[ -z "$project" ]]; then
        return 1
    fi
    
    log_info "Searching for similar services (iacp, truebid, etc.)..."
    
    # Search across all regions
    local services=$(gcloud run services list --project="$project" --format="table(name,location,url)" 2>/dev/null | grep -iE "iacp|truebid|portal" || true)
    
    if [[ -n "$services" ]]; then
        echo ""
        echo "$services"
        echo ""
        return 0
    fi
    
    return 1
}

# Generate GitHub Actions workflow with detected config
generate_workflow() {
    local service_name="${1:-my-service}"
    local project="${2:-}"
    local region="${3:-us-central1}"
    local repo="${4:-}"
    
    # Convert to lowercase
    service_name=$(echo "$service_name" | tr '[:upper:]' '[:lower:]')
    project=$(echo "$project" | tr '[:upper:]' '[:lower:]')
    repo=$(echo "$repo" | tr '[:upper:]' '[:lower:]')
    
    log_info "Generating workflow for service: $service_name"
    
    local workflow_dir=".github/workflows"
    local workflow_file="$workflow_dir/deploy-cloudrun.yml"
    
    if [[ ! -d "$workflow_dir" ]]; then
        mkdir -p "$workflow_dir"
        log_success "Created $workflow_dir directory"
    fi
    
    cat > "$workflow_file" << EOF
# Auto-generated by cloudrun-deploy skill
# Generated: $(date)
# Service: $service_name
# Project: $project
# Region: $region

name: Deploy to Cloud Run

on:
  push:
    branches:
      - main
  workflow_dispatch:

env:
  SERVICE_NAME: $service_name
  REGION: $region
  PROJECT_ID: $project
  GAR_REPO_NAME: ${repo:-iacp-2-0-repo}
  NODE_VERSION: '20'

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

      - name: Authenticate to Google Cloud
        id: auth
        uses: google-github-actions/auth@v2
        with:
          credentials_json: \${{ secrets.GCP_SA_KEY }}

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
      - name: Authenticate to Google Cloud
        id: auth
        uses: google-github-actions/auth@v2
        with:
          credentials_json: \${{ secrets.GCP_SA_KEY }}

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

      - name: Show deployment info
        run: |
          echo "=========================================="
          echo "✅ Deployment Successful!"
          echo "=========================================="
          echo "Service: \${{ needs.validate.outputs.service_name_lower }}"
          echo "Region: \${{ env.REGION }}"
          echo "URL: \${{ steps.deploy.outputs.url }}"
          echo "=========================================="
EOF

    log_success "Workflow created: $workflow_file"
}

# Create service account key (if needed)
create_service_account_key() {
    local project=$(gcloud config get-value project 2>/dev/null)
    
    if [[ -z "$project" ]]; then
        log_error "No project configured"
        return 1
    fi
    
    log_info "Creating service account and key..."
    
    local sa_name="cloudrun-deployer@$project.iam.gserviceaccount.com"
    local key_file="$HOME/.config/gcloud/$project-sa-key.json"
    
    # Check if service account exists
    if ! gcloud iam service-accounts describe "$sa_name" --project="$project" &>/dev/null; then
        log_info "Creating service account: $sa_name"
        gcloud iam service-accounts create cloudrun-deployer \
            --display-name="Cloud Run Deployer" \
            --project="$project"
    fi
    
    # Grant required roles
    log_info "Granting IAM roles..."
    gcloud projects add-iam-policy-binding "$project" \
        --member="serviceAccount:$sa_name" \
        --role="roles/run.admin" \
        --quiet &>/dev/null || true
    
    gcloud projects add-iam-policy-binding "$project" \
        --member="serviceAccount:$sa_name" \
        --role="roles/artifactregistry.admin" \
        --quiet &>/dev/null || true
    
    # Create key
    if [[ ! -f "$key_file" ]]; then
        log_info "Creating service account key: $key_file"
        gcloud iam service-accounts keys create "$key_file" \
            --iam-account="$sa_name" \
            --project="$project"
        log_success "Key created: $key_file"
        log_tip "Add this file content as GCP_SA_KEY secret in GitHub"
    else
        log_success "Key already exists: $key_file"
    fi
}

# Full detection and setup
detect_and_setup() {
    local service_name="${1:-}"
    
    log_info "=== GCP Configuration Auto-Detection ==="
    echo ""
    
    check_gcloud || exit 1
    echo ""
    
    get_project || exit 1
    get_region || DETECTED_CONFIG+=("GCP_REGION=us-central1")
    get_service_account
    find_artifact_repos || true
    echo ""
    
    # Show existing services
    list_services || true
    detect_similar_services || true
    
    # Summary
    echo ""
    log_info "=== Detected Configuration ==="
    for config in "${DETECTED_CONFIG[@]}"; do
        echo "  $config"
    done
    echo ""
    
    # Offer to create workflow
    if [[ -n "$service_name" ]]; then
        local project=$(gcloud config get-value project 2>/dev/null)
        local region=$(gcloud config get-value run/region 2>/dev/null || echo "us-central1")
        local repo="${DETECTED_CONFIG[*]#GAR_REPO_NAME=}"
        
        read -p "Generate GitHub Actions workflow for '$service_name'? (y/n) " -n 1 -r
        echo
        if [[ $REPLY =~ ^[Yy]$ ]]; then
            generate_workflow "$service_name" "$project" "$region" "$repo"
        fi
        
        read -p "Create service account key? (y/n) " -n 1 -r
        echo
        if [[ $REPLY =~ ^[Yy]$ ]]; then
            create_service_account_key
        fi
    fi
}

# Show help
show_help() {
    cat << EOF
GCP Configuration Auto-Detection

Usage: $(basename "$0") [command] [options]

Commands:
  detect      Full detection and setup (default)
  project     Get project ID only
  region      Get region only
  services    List Cloud Run services
  repos       List Artifact Registry repos
  generate    Generate workflow for a service
  create-sa   Create service account and key
  help        Show this help

Options:
  --service NAME   Service name for workflow generation
  --output FILE    Write config to file

Examples:
  $(basename "$0") detect
  $(basename "$0") services
  $(basename "$0") generate --service iacp-2-1
  $(basename "$0") create-sa

EOF
}

# Parse arguments
SERVICE_NAME=""
case "${1:-detect}" in
    detect)
        shift
        while [[ $# -gt 0 ]]; do
            case $1 in
                --service|-s) SERVICE_NAME="$2"; shift 2 ;;
                *) shift ;;
            esac
        done
        detect_and_setup "$SERVICE_NAME"
        ;;
    project)
        get_project
        ;;
    region)
        get_region
        ;;
    services)
        list_services
        ;;
    repos)
        find_artifact_repos
        ;;
    generate)
        shift
        while [[ $# -gt 0 ]]; do
            case $1 in
                --service|-s) SERVICE_NAME="$2"; shift 2 ;;
                *) shift ;;
            esac
        done
        project=$(gcloud config get-value project 2>/dev/null)
        region=$(gcloud config get-value run/region 2>/dev/null || echo "us-central1")
        generate_workflow "${SERVICE_NAME:-my-service}" "$project" "$region" ""
        ;;
    create-sa)
        create_service_account_key
        ;;
    help|--help|-h)
        show_help
        ;;
    *)
        log_error "Unknown command: $1"
        show_help
        exit 1
        ;;
esac
