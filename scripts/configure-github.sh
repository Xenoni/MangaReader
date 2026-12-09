#!/usr/bin/env bash
# Makes the repository public and applies GitHub's security settings. Run it once, on release day
# (several settings only exist for public repos on the free plan).
#
# Before running it:
#  1. Review the whole history (gitleaks git ., authors with a noreply email, no local paths).
#  2. Check there are no sources for specific sites other than MangaDex (git grep their domains).
#  3. Check that CI passes on main.
set -euo pipefail
REPO="${1:-Xenoni/MangaReader}"
R="repos/$REPO"

gh repo edit "$REPO" --visibility public --accept-visibility-change-consequences

# Private vulnerability reporting (SECURITY.md points to it) and dependency alerts.
gh api -X PUT "$R/private-vulnerability-reporting"
gh api -X PUT "$R/vulnerability-alerts"

# Secret scanning and push protection.
gh api -X PATCH "$R" --input - <<'JSON'
{"security_and_analysis": {"secret_scanning": {"status": "enabled"},
                           "secret_scanning_push_protection": {"status": "enabled"}}}
JSON

# Actions: GitHub's own actions only, pinned to a commit; read-only token by default;
# workflows can't approve PRs; PRs from any outside contributor need approval to run.
gh api -X PUT "$R/actions/permissions" --input - <<'JSON'
{"enabled": true, "allowed_actions": "selected", "sha_pinning_required": true}
JSON
gh api -X PUT "$R/actions/permissions/selected-actions" --input - <<'JSON'
{"github_owned_allowed": true, "verified_allowed": false, "patterns_allowed": []}
JSON
gh api -X PUT "$R/actions/permissions/workflow" --input - <<'JSON'
{"default_workflow_permissions": "read", "can_approve_pull_request_reviews": false}
JSON
gh api -X PUT "$R/actions/permissions/fork-pr-contributor-approval" --input - <<'JSON'
{"approval_policy": "all_external_contributors"}
JSON

# main: no force pushes or deletion; PRs need the code owner's review and passing CI.
# enforce_admins is false: the owner can still push directly.
gh api -X PUT "$R/branches/main/protection" --input - <<'JSON'
{"required_status_checks": {"strict": false,
                            "contexts": ["Tests (Linux)", "Secrets (gitleaks)", "IPA (macOS)"]},
 "enforce_admins": false,
 "required_pull_request_reviews": {"require_code_owner_reviews": true, "required_approving_review_count": 1},
 "restrictions": null, "allow_force_pushes": false, "allow_deletions": false}
JSON

# Version tags (v*): they can't be moved or deleted, so a published version can't quietly
# change commits.
gh api -X POST "$R/rulesets" --input - <<'JSON'
{"name": "Version tags", "target": "tag", "enforcement": "active",
 "conditions": {"ref_name": {"include": ["refs/tags/v*"], "exclude": []}},
 "rules": [{"type": "deletion"}, {"type": "update"}, {"type": "non_fast_forward"}]}
JSON

gh api "$R" --jq '{visibility, security_and_analysis}'
