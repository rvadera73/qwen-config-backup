# Cloud Run Deployment Skill - Usage Examples

## Quick Start (Zero-Secrets with Workload Identity Federation)

### One-Time Setup

```bash
# Setup Workload Identity Federation (authenticates GitHub to GCP without secrets)
bash .qwen/skills/cloudrun-deploy/scripts/setup-wif.sh

# This will:
# 1. Enable required APIs (IAM, Cloud Resource Manager)
# 2. Create Workload Identity Pool
# 3. Create OIDC Provider for GitHub Actions
# 4. Create Service Account with required IAM roles
# 5. Configure workload identity binding
# 6. Generate workflow file with WIF configuration
```

### Deploy Your Project

```bash
# Auto-detect GCP config and generate workflow
bash .qwen/skills/cloudrun-deploy/scripts/detect-gcp-config.sh detect --service iacp-2-1

# Push to trigger deployment
git push
```

**That's it! No GitHub secrets needed!**

---

## Why Workload Identity Federation?

| Traditional SA Keys | Workload Identity Federation |
|---------------------|------------------------------|
| ❌ Store key in GitHub secrets | ✅ No secrets stored |
| ❌ Long-lived credentials | ✅ Short-lived tokens (1 hour) |
| ❌ Manual rotation | ✅ Automatic rotation |
| ❌ Risk of key leakage | ✅ OIDC-based authentication |
| ❌ Setup per environment | ✅ One setup, all environments |

---

## How It Works

```
┌─────────────────┐     ┌──────────────────┐     ┌─────────────────┐
│  GitHub Actions │────▶│  GCP IAM OIDC    │────▶│  Cloud Run      │
│                 │     │  Provider        │     │  Deployment     │
└─────────────────┘     └──────────────────┘     └─────────────────┘
       │                        │                        │
       │ 1. Request OIDC token  │                        │
       │───────────────────────▶│                        │
       │                        │                        │
       │ 2. Verify & exchange   │                        │
       │    for GCP credentials │                        │
       │◀───────────────────────│                        │
       │                        │                        │
       │ 3. Deploy with         │                        │
       │    short-lived creds   │───────────────────────▶│
       │                        │                        │
```

---

## Manual Workflow Setup

If auto-detect doesn't work:

```bash
# Copy WIF-enabled template
cp .qwen/skills/cloudrun-deploy/workflows/deploy-cloudrun-wif.yml .github/workflows/deploy-cloudrun.yml

# Or copy the zero-config template
cp .qwen/skills/cloudrun-deploy/workflows/deploy-cloudrun-zero-config.yml .github/workflows/deploy-cloudrun.yml
```

---

## Common Scenarios

### Scenario 1: Fix "repository name must be lowercase" Error

```bash
# Run the troubleshooter
bash .qwen/skills/cloudrun-deploy/scripts/troubleshoot.sh diagnose

# Auto-fix the issue
bash .qwen/skills/cloudrun-deploy/scripts/troubleshoot.sh fix

# Or manually edit the workflow:
# Change: SERVICE_NAME: My-App
# To:     SERVICE_NAME: my-app
```

### Scenario 2: Setup Multi-Environment Deployment

Create separate workflow files for each environment:

```yaml
# .github/workflows/cd-frontend-dev.yml
env:
  SERVICE_NAME: my-frontend-dev
  REGION: us-central1

# .github/workflows/cd-frontend-prod.yml
env:
  SERVICE_NAME: my-frontend-prod
  REGION: us-central1
```

### Scenario 3: Reuse Artifact Registry Across Projects

```yaml
# Project 1 (iacp-2.0)
GAR_REPO_NAME: iacp-2-0-repo

# Project 2 (iacp-2.1) - reuse same registry
GAR_REPO_NAME: iacp-2-0-repo
SERVICE_NAME: iacp-2-1  # Different service name, same registry
```

### Scenario 4: Deploy with Environment Variables

```yaml
- name: Deploy to Cloud Run
  uses: google-github-actions/deploy-cloudrun@v2
  with:
    service: ${{ env.SERVICE_NAME }}
    region: ${{ env.REGION }}
    image: ${{ steps.build.outputs.image }}
    flags: |
      --set-env-vars API_KEY=${{ secrets.API_KEY }}
      --set-env-vars ENVIRONMENT=production
```

---

## Troubleshooting Commands

### Run Diagnostics
```bash
bash .qwen/skills/cloudrun-deploy/scripts/troubleshoot.sh diagnose
```

### Generate Report
```bash
bash .qwen/skills/cloudrun-deploy/scripts/troubleshoot.sh report
```

### Parse Error Logs
```bash
# Copy error from GitHub Actions output
cat error-log.txt | bash .qwen/skills/cloudrun-deploy/scripts/troubleshoot.sh parse
```

---

## Error Reference

| Error | Command to Fix |
|-------|---------------|
| `repository name must be lowercase` | `troubleshoot.sh fix` |
| `invalid tag` | Check image URI format in workflow |
| `permission denied` | Verify IAM roles on service account |
| `secret not found` | Add secret in GitHub repo settings |

---

## Best Practices Checklist

- [ ] Service name is all lowercase
- [ ] Using GAR (`REGION-docker.pkg.dev`) not GCR (`gcr.io`)
- [ ] Image tags use commit SHA for immutability
- [ ] Secrets stored in GitHub, not in code
- [ ] Service account has required IAM roles
- [ ] Workflow has validation job before deploy

---

## Example: Complete Setup for IACP-2.1

```yaml
# .github/workflows/deploy-cloudrun.yml
name: Deploy to Cloud Run

env:
  SERVICE_NAME: iacp-2-1  # Lowercase!
  REGION: us-central1
  PROJECT_ID: ${{ secrets.GCP_PROJECT_ID }}
  GAR_REPO_NAME: iacp-2-0-repo  # Reuse from IACP-2.0
```

**Secrets to configure:**
```
GCP_PROJECT_ID = your-project-id
GCP_REGION = us-central1
GCP_SA_KEY = {service account key JSON}
```

**Deploy:**
```bash
# Push triggers automatic deployment
git push origin main

# Or trigger manually
gh workflow run deploy-cloudrun.yml
```

---

## Skill Invocation Examples

When working with Qwen Code:

```
User: "Set up Cloud Run deployment for this project"
Assistant: [Invokes cloudrun-deploy skill]
```

```
User: "My deployment failed with 'repository name must be lowercase'"
Assistant: [Invokes cloudrun-deploy skill → troubleshoot.sh fix]
```

```
User: "Create a deployment workflow for dev and prod environments"
Assistant: [Invokes cloudrun-deploy skill → creates multi-env workflows]
```
