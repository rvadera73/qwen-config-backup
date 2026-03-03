# Cloud Run Deployment Skill

**Purpose:** Automated, enterprise-grade Google Cloud Run deployments with zero manual intervention.

---

## Capabilities

1. **Auto-Detect GCP Configuration** - Reads project ID, region from local `gcloud` config
2. **Workload Identity Federation** - Secure authentication without storing secrets
3. **GitHub Actions Workflow Setup** - Creates CI/CD pipeline for automatic deployments on push
4. **Image Registry Configuration** - Sets up Artifact Registry with correct naming conventions
5. **Service Deployment** - Deploys to Cloud Run with optimal production settings
6. **Error Diagnosis** - Identifies and fixes common deployment failures
7. **Multi-Environment Support** - Handles dev/test/prod environments

---

## Authentication Options

### Option 1: Workload Identity Federation (Recommended - Zero Secrets)

| Benefit | Description |
|---------|-------------|
| **No secrets** | GitHub authenticates via OIDC |
| **Auto-rotation** | Tokens expire every hour |
| **More secure** | No long-lived credentials to leak |
| **One-time setup** | Run script once, works forever |

```bash
bash .qwen/skills/cloudrun-deploy/scripts/setup-wif.sh
```

### Option 2: Service Account Key (Legacy - 1 Secret)

Only `GCP_SA_KEY` secret needed. Project/region auto-detected.

---

## Quick Start (Zero-Config + Zero-Secrets)

```bash
# 1. Setup Workload Identity Federation (one-time)
bash .qwen/skills/cloudrun-deploy/scripts/setup-wif.sh

# 2. Auto-detect GCP config and generate workflow
bash .qwen/skills/cloudrun-deploy/scripts/detect-gcp-config.sh detect --service YOUR-SERVICE-NAME

# 3. Push to deploy!
git push
```

**No GitHub secrets needed!**

---

## Usage

Invoke this skill when:
- Setting up Cloud Run deployment for a new project
- Debugging failed Cloud Run deployments
- Creating enterprise CI/CD pipelines
- Validating GCP deployment configuration

### Commands

```bash
# Run the deployment setup script
./scripts/cloudrun-deploy.sh

# Or invoke via skill
skill: "cloudrun-deploy"
```

---

## Common Issues & Fixes

| Error | Cause | Fix |
|-------|-------|-----|
| `repository name must be lowercase` | Uppercase in SERVICE_NAME or PROJECT_ID | Use `.toLowerCase()` on all identifiers |
| `failed to build: invalid tag` | Malformed image URI | Ensure format: `REGION-docker.pkg.dev/PROJECT_ID/REPO/SERVICE:TAG` |
| `permission denied` | Missing IAM permissions | Grant `roles/run.admin` and `roles/artifactregistry.admin` |
| `secrets not found` | GitHub secrets not configured | Add secrets in repo Settings → Secrets → Actions |

---

## Best Practices

1. **Always lowercase**: Service names, repository names, and image tags must be lowercase
2. **Use GAR over GCR**: Google Artifact Registry (`REGION-docker.pkg.dev`) is preferred over legacy GCR (`gcr.io`)
3. **SHA-based tags**: Use commit SHA for immutable deployments
4. **Min-instances = 0**: For cost optimization in dev environments
5. **Concurrency tuning**: Set `--concurrency` based on workload (80-100 for CPU-bound, 1 for I/O-bound)

---

## Files in This Skill

- `SKILL.md` - This documentation
- `scripts/deploy.sh` - Deployment automation script
- `workflows/deploy-cloudrun.yml` - GitHub Actions template
- `validate.sh` - Pre-deployment validation script

---

## Example Invocation

```
User: "Deploy this project to Cloud Run"
Assistant: [Invokes cloudrun-deploy skill]
```

The skill will:
1. Check for required secrets
2. Validate service naming conventions
3. Create/update GitHub Actions workflow
4. Trigger deployment on push

---

## Related Skills

- `gcp-iam` - IAM and service account setup
- `github-secrets` - GitHub Actions secrets management
- `docker-build` - Container image build optimization
