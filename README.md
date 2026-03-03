# Qwen Configuration Backup

**Purpose:** Backup and recovery of Qwen Code configuration, skills, and settings.

**Owner:** Rahul Vadera  
**Last Backup:** 2026-03-03

---

## What's Backed Up

| File/Directory | Purpose | Restore Priority |
|----------------|---------|------------------|
| `skills/` | Custom skills (Cloud Run deploy, etc.) | 🔴 Critical |
| `QWEN.md` | User memories and preferences | 🔴 Critical |
| `output-language.md` | Output language configuration | 🟡 Medium |
| `settings.json` | UI and model settings | 🟡 Medium |
| `README.md` | This documentation | 🟢 Low |

---

## Restore Instructions

### Quick Restore (New Machine)

```bash
# 1. Clone this backup
git clone https://github.com/rvadera73/qwen-config-backup.git
cd qwen-config-backup

# 2. Copy to Qwen config directory
# Windows:
xcopy /E /I /Y . "%USERPROFILE%\.qwen\"

# macOS/Linux:
cp -r . ~/.qwen/
```

### Selective Restore

```bash
# Restore only skills
cp -r skills/* ~/.qwen/skills/

# Restore only memories
cp QWEN.md ~/.qwen/

# Restore only language settings
cp output-language.md ~/.qwen/
```

---

## Skills Included

### cloudrun-deploy
**Purpose:** Automated Google Cloud Run deployments with Workload Identity Federation

**Files:**
- `scripts/setup-wif.sh` - One-time WIF setup
- `scripts/detect-gcp-config.sh` - Auto-detect GCP configuration
- `scripts/deploy.sh` - Deployment automation
- `scripts/troubleshoot.sh` - Debug deployments
- `workflows/deploy-cloudrun-wif.yml` - Zero-secrets workflow

**Usage:**
```bash
bash ~/.qwen/skills/cloudrun-deploy/scripts/setup-wif.sh
bash ~/.qwen/skills/cloudrun-deploy/scripts/detect-gcp-config.sh detect --service my-app
```

---

## Backup Schedule

| Trigger | Action |
|---------|--------|
| After creating new skill | Commit to backup |
| After modifying QWEN.md | Commit to backup |
| Monthly | Verify backup integrity |

---

## Security Notes

⚠️ **DO NOT backup:**
- `oauth_creds.json` - Contains sensitive tokens
- `installation_id` - Machine-specific
- `debug/` - Debug logs
- `tmp/` - Temporary files

These are excluded via `.gitignore`.

---

## Version History

| Date | Changes |
|------|---------|
| 2026-03-03 | Initial backup - Cloud Run deploy skill |

---

## Recovery Checklist

- [ ] Clone backup repository
- [ ] Copy files to `~/.qwen/`
- [ ] Verify skills are accessible
- [ ] Test one skill execution
- [ ] Update OAuth if needed (manual)

---

## Contact

For questions about this backup, contact: ravjdpr@gmail.com
