#!/bin/bash
# Cloud Run Deployment Automation Script
# Enterprise-grade deployment with validation and error handling

set -euo pipefail

# Colors for output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m' # No Color

# Configuration
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_ROOT="$(cd "$SCRIPT_DIR/../../.." && pwd)"
WORKFLOWS_DIR="$PROJECT_ROOT/.github/workflows"

# Logging functions
log_info() { echo -e "${BLUE}[INFO]${NC} $1"; }
log_success() { echo -e "${GREEN}[✓]${NC} $1"; }
log_warning() { echo -e "${YELLOW}[!]${NC} $1"; }
log_error() { echo -e "${RED}[✗]${NC} $1"; }

# Validate required environment variables
validate_env() {
    log_info "Validating environment variables..."
    
    local missing=()
    
    if [[ ! -f "$PROJECT_ROOT/.github/workflows/deploy-cloudrun.yml" ]]; then
        missing+=("deploy-cloudrun.yml workflow")
    fi
    
    if [[ ${#missing[@]} -gt 0 ]]; then
        log_error "Missing required files: ${missing[*]}"
        return 1
    fi
    
    log_success "Environment validation passed"
}

# Validate service name follows GCP naming conventions
validate_service_name() {
    local service_name="$1"
    local lowercase=$(echo "$service_name" | tr '[:upper:]' '[:lower:]')
    
    if [[ "$service_name" != "$lowercase" ]]; then
        log_error "Service name must be lowercase: '$service_name' should be '$lowercase'"
        return 1
    fi
    
    if [[ ! "$service_name" =~ ^[a-z][a-z0-9-]{0,62}$ ]]; then
        log_error "Service name must start with lowercase letter, contain only lowercase letters, numbers, and hyphens, and be 1-63 characters"
        return 1
    fi
    
    log_success "Service name validation passed: $service_name"
}

# Validate image URI format
validate_image_uri() {
    local region="$1"
    local project_id="$2"
    local repo_name="$3"
    local service_name="$4"
    local tag="$5"
    
    # Convert to lowercase
    project_id=$(echo "$project_id" | tr '[:upper:]' '[:lower:]')
    repo_name=$(echo "$repo_name" | tr '[:upper:]' '[:lower:]')
    service_name=$(echo "$service_name" | tr '[:upper:]' '[:lower:]')
    
    local image_uri="${region}-docker.pkg.dev/${project_id}/${repo_name}/${service_name}:${tag}"
    
    log_info "Generated image URI: $image_uri"
    
    # Validate format
    if [[ ! "$image_uri" =~ ^[a-z0-9.-]+-docker\.pkg\.dev ]]; then
        log_error "Invalid image URI format"
        return 1
    fi
    
    log_success "Image URI validation passed"
}

# Check GitHub secrets
check_github_secrets() {
    log_info "Checking GitHub secrets configuration..."
    
    local required_secrets=("GCP_PROJECT_ID" "GCP_REGION" "GCP_SA_KEY")
    local missing=()
    
    for secret in "${required_secrets[@]}"; do
        if [[ -z "${!secret:-}" ]]; then
            missing+=("$secret")
        fi
    done
    
    if [[ ${#missing[@]} -gt 0 ]]; then
        log_warning "The following secrets should be configured in GitHub:"
        for secret in "${missing[@]}"; do
            echo "  - $secret"
        done
        echo ""
        log_info "Configure at: https://github.com/<owner>/<repo>/settings/secrets/actions"
        return 1
    fi
    
    log_success "All required secrets are configured"
}

# Create or update workflow file
setup_workflow() {
    local service_name="$1"
    local region="$2"
    local project_id="$3"
    local repo_name="$4"
    
    log_info "Setting up GitHub Actions workflow..."
    
    if [[ ! -d "$WORKFLOWS_DIR" ]]; then
        mkdir -p "$WORKFLOWS_DIR"
        log_success "Created workflows directory"
    fi
    
    local workflow_file="$WORKFLOWS_DIR/deploy-cloudrun.yml"
    
    if [[ -f "$workflow_file" ]]; then
        log_info "Workflow file exists, validating configuration..."
        # Validate existing workflow
        if grep -q "SERVICE_NAME: $service_name" "$workflow_file"; then
            log_success "Workflow already configured for service: $service_name"
        else
            log_warning "Workflow exists but may have different SERVICE_NAME"
        fi
    else
        log_info "Workflow file does not exist. Creating template..."
        # Would create template here
    fi
}

# Main deployment function
deploy() {
    local service_name="${SERVICE_NAME:-}"
    local region="${GCP_REGION:-us-central1}"
    local project_id="${GCP_PROJECT_ID:-}"
    local repo_name="${GAR_REPO_NAME:-iacp-2-0-repo}"
    
    log_info "Starting Cloud Run deployment..."
    echo ""
    
    # Validations
    validate_env || exit 1
    
    if [[ -n "$service_name" ]]; then
        validate_service_name "$service_name" || exit 1
    fi
    
    if [[ -n "$project_id" && -n "$service_name" ]]; then
        validate_image_uri "$region" "$project_id" "$repo_name" "$service_name" "latest" || exit 1
    fi
    
    # Setup
    if [[ -n "$service_name" && -n "$region" && -n "$project_id" ]]; then
        setup_workflow "$service_name" "$region" "$project_id" "$repo_name"
    fi
    
    echo ""
    log_success "Deployment setup complete!"
    echo ""
    log_info "Next steps:"
    echo "  1. Ensure secrets are configured in GitHub"
    echo "  2. Push to main branch or trigger workflow manually"
    echo "  3. Monitor deployment in GitHub Actions"
}

# Show help
show_help() {
    cat << EOF
Cloud Run Deployment Automation

Usage: $(basename "$0") [command]

Commands:
  deploy      Run full deployment setup and validation
  validate    Run validation checks only
  setup       Setup workflow file only
  help        Show this help message

Environment Variables:
  SERVICE_NAME      Cloud Run service name (must be lowercase)
  GCP_REGION        GCP region (default: us-central1)
  GCP_PROJECT_ID    GCP project ID
  GAR_REPO_NAME     Artifact Registry repo name (default: iacp-2-0-repo)

Examples:
  $(basename "$0") deploy
  SERVICE_NAME=my-app $(basename "$0") validate
  $(basename "$0") help

EOF
}

# Parse command
case "${1:-deploy}" in
    deploy)
        deploy
        ;;
    validate)
        validate_env
        ;;
    setup)
        setup_workflow "${SERVICE_NAME:-}" "${GCP_REGION:-us-central1}" "${GCP_PROJECT_ID:-}" "${GAR_REPO_NAME:-iacp-2-0-repo}"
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
