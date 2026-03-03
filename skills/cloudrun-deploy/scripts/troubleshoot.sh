#!/bin/bash
# Cloud Run Deployment Troubleshooting Utility
# Diagnoses and fixes common deployment issues

set -euo pipefail

# Colors
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
CYAN='\033[0;36m'
NC='\033[0m'

# Logging
log_info() { echo -e "${BLUE}[INFO]${NC} $1"; }
log_success() { echo -e "${GREEN}[✓]${NC} $1"; }
log_warning() { echo -e "${YELLOW}[!]${NC} $1"; }
log_error() { echo -e "${RED}[✗]${NC} $1"; }
log_tip() { echo -e "${CYAN}[TIP]${NC} $1"; }

# Issue: repository name must be lowercase
check_lowercase_naming() {
    log_info "Checking naming conventions..."
    
    local issues=()
    
    # Check workflow file for uppercase in SERVICE_NAME
    if [[ -f ".github/workflows/deploy-cloudrun.yml" ]]; then
        local service_name=$(grep -E "^\s*SERVICE_NAME:" .github/workflows/deploy-cloudrun.yml | head -1 | awk '{print $2}')
        if [[ -n "$service_name" ]]; then
            local lowercase=$(echo "$service_name" | tr '[:upper:]' '[:lower:]')
            if [[ "$service_name" != "$lowercase" ]]; then
                issues+=("SERVICE_NAME '$service_name' contains uppercase. Should be '$lowercase'")
            fi
        fi
    fi
    
    # Check PROJECT_ID from secrets (if available)
    if [[ -n "${GCP_PROJECT_ID:-}" ]]; then
        local lowercase=$(echo "$GCP_PROJECT_ID" | tr '[:upper:]' '[:lower:]')
        if [[ "$GCP_PROJECT_ID" != "$lowercase" ]]; then
            issues+=("GCP_PROJECT_ID '$GCP_PROJECT_ID' contains uppercase. Should be '$lowercase'")
        fi
    fi
    
    if [[ ${#issues[@]} -gt 0 ]]; then
        log_error "Naming convention issues found:"
        for issue in "${issues[@]}"; do
            echo "  - $issue"
        done
        return 1
    fi
    
    log_success "Naming conventions OK"
}

# Issue: invalid tag format
check_image_uri_format() {
    log_info "Checking image URI format..."
    
    if [[ -f ".github/workflows/deploy-cloudrun.yml" ]]; then
        # Check if using GAR (preferred) vs GCR (legacy)
        if grep -q "gcr\.io" .github/workflows/deploy-cloudrun.yml; then
            log_warning "Workflow uses legacy GCR (gcr.io). Consider migrating to GAR (REGION-docker.pkg.dev)"
        fi
        
        # Check GAR format
        if grep -q "docker\.pkg\.dev" .github/workflows/deploy-cloudrun.yml; then
            log_success "Using Google Artifact Registry (recommended)"
        fi
    fi
}

# Check required secrets
check_secrets() {
    log_info "Checking GitHub secrets..."
    
    local required=("GCP_PROJECT_ID" "GCP_REGION" "GCP_SA_KEY")
    local missing=()
    
    # Note: Can't actually read secrets, just check if they're referenced
    if [[ -f ".github/workflows/deploy-cloudrun.yml" ]]; then
        for secret in "${required[@]}"; do
            if ! grep -q "$secret" .github/workflows/deploy-cloudrun.yml; then
                missing+=("$secret")
            fi
        done
    fi
    
    if [[ ${#missing[@]} -gt 0 ]]; then
        log_warning "These secrets may not be configured:"
        for secret in "${missing[@]}"; do
            echo "  - $secret"
        done
        log_tip "Configure at: https://github.com/<owner>/<repo>/settings/secrets/actions"
        return 1
    fi
    
    log_success "All required secrets referenced in workflow"
}

# Check IAM permissions
check_iam_permissions() {
    log_info "Checking IAM permissions requirements..."
    
    cat << EOF

Required IAM roles for Service Account:
  ✓ roles/run.admin          - Cloud Run deployment
  ✓ roles/artifactregistry.admin - Artifact Registry access
  ✓ roles/logging.logWriter  - Cloud Logging
  ✓ roles/monitoring.metricWriter - Cloud Monitoring

To verify:
  gcloud projects get-iam-policy PROJECT_ID \
    --flatten="bindings[].members" \
    --format="table(bindings.role)" \
    --filter="bindings.members:SERVICE_ACCOUNT_EMAIL"

EOF
}

# Parse workflow logs for errors
parse_error_logs() {
    local log_input="$1"
    
    if echo "$log_input" | grep -qi "repository name must be lowercase"; then
        log_error "FOUND: Lowercase naming violation"
        log_tip "Fix: Change SERVICE_NAME to all lowercase in workflow file"
        return 0
    fi
    
    if echo "$log_input" | grep -qi "invalid tag"; then
        log_error "FOUND: Invalid image tag format"
        log_tip "Fix: Ensure image URI format is: REGION-docker.pkg.dev/PROJECT_ID/REPO/SERVICE:TAG"
        return 0
    fi
    
    if echo "$log_input" | grep -qi "permission denied"; then
        log_error "FOUND: IAM permission issue"
        log_tip "Fix: Grant required IAM roles to service account"
        return 0
    fi
    
    if echo "$log_input" | grep -qi "secret.*not found"; then
        log_error "FOUND: Missing secret"
        log_tip "Fix: Add the missing secret in GitHub repository settings"
        return 0
    fi
    
    return 1
}

# Quick fix for lowercase naming
fix_lowercase_naming() {
    local file=".github/workflows/deploy-cloudrun.yml"
    
    if [[ ! -f "$file" ]]; then
        log_error "Workflow file not found: $file"
        return 1
    fi
    
    log_info "Fixing lowercase naming in $file..."
    
    # Find SERVICE_NAME line and convert to lowercase
    local service_name=$(grep -E "^\s*SERVICE_NAME:" "$file" | head -1 | awk '{print $2}')
    if [[ -n "$service_name" ]]; then
        local lowercase=$(echo "$service_name" | tr '[:upper:]' '[:lower:]')
        if [[ "$service_name" != "$lowercase" ]]; then
            sed -i "s/SERVICE_NAME: $service_name/SERVICE_NAME: $lowercase/" "$file"
            log_success "Fixed: SERVICE_NAME changed from '$service_name' to '$lowercase'"
            return 0
        fi
    fi
    
    log_info "No lowercase issues found in SERVICE_NAME"
}

# Generate diagnostic report
generate_report() {
    cat << EOF

========================================
  Cloud Run Deployment Diagnostic Report
========================================
  Project: $(pwd)
  Date: $(date)
  
WORKFLOW FILE:
  $(if [[ -f ".github/workflows/deploy-cloudrun.yml" ]]; then echo "✓ Found"; else echo "✗ Not found"; fi)

SERVICE NAME:
  $(grep -E "^\s*SERVICE_NAME:" .github/workflows/deploy-cloudrun.yml 2>/dev/null | head -1 || echo "  Not configured")

IMAGE REGISTRY:
  $(if grep -q "docker\.pkg\.dev" .github/workflows/deploy-cloudrun.yml 2>/dev/null; then echo "✓ Google Artifact Registry"; elif grep -q "gcr\.io" .github/workflows/deploy-cloudrun.yml 2>/dev/null; then echo "! Legacy GCR (consider migrating)"; else echo "Not configured"; fi)

SECRETS REFERENCED:
$(grep -oE '\$\{\{\s*secrets\.[A-Z_]+\s*\}\}' .github/workflows/deploy-cloudrun.yml 2>/dev/null | sort -u | sed 's/^/  /' || echo "  None found")

========================================
EOF
}

# Main diagnostic run
run_diagnostics() {
    log_info "Running Cloud Run deployment diagnostics..."
    echo ""
    
    local exit_code=0
    
    check_lowercase_naming || exit_code=1
    check_image_uri_format
    check_secrets || exit_code=1
    check_iam_permissions
    
    echo ""
    if [[ $exit_code -eq 0 ]]; then
        log_success "All diagnostics passed!"
    else
        log_error "Issues found. Review and fix before deploying."
    fi
    
    return $exit_code
}

# Show help
show_help() {
    cat << EOF
Cloud Run Deployment Troubleshooting Utility

Usage: $(basename "$0") [command]

Commands:
  diagnose    Run full diagnostic check
  check       Alias for diagnose
  fix         Auto-fix common issues
  report      Generate diagnostic report
  parse       Parse error logs (pipe in logs)
  help        Show this help

Examples:
  $(basename "$0") diagnose
  $(basename "$0") fix
  $(basename "$0") report
  cat error.log | $(basename "$0") parse

EOF
}

# Parse command
case "${1:-diagnose}" in
    diagnose|check)
        run_diagnostics
        ;;
    fix)
        fix_lowercase_naming
        ;;
    report)
        generate_report
        ;;
    parse)
        if [[ -t 0 ]]; then
            log_error "Please pipe log output: cat error.log | $(basename "$0") parse"
            exit 1
        fi
        parse_error_logs "$(cat)"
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
