#!/usr/bin/env bash
# Hace público el repositorio y aplica los ajustes de seguridad de GitHub. Se ejecuta una vez, el día
# de la publicación (varios ajustes solo existen en repos públicos en el plan gratuito).
#
# Antes de ejecutarlo:
#  1. Revisar el historial completo (gitleaks git ., autores con correo noreply, sin rutas locales).
#  2. Comprobar que no hay fuentes de sitios concretos aparte de MangaDex (git grep de sus dominios).
#  3. Comprobar que el CI pasa en main.
set -euo pipefail
REPO="${1:-Xenoni/MangaReader}"
R="repos/$REPO"

gh repo edit "$REPO" --visibility public --accept-visibility-change-consequences

# Avisos privados de vulnerabilidades (SECURITY.md remite a ellos) y alertas de dependencias.
gh api -X PUT "$R/private-vulnerability-reporting"
gh api -X PUT "$R/vulnerability-alerts"

# Detección de secretos y bloqueo al hacer push.
gh api -X PATCH "$R" --input - <<'JSON'
{"security_and_analysis": {"secret_scanning": {"status": "enabled"},
                           "secret_scanning_push_protection": {"status": "enabled"}}}
JSON

# Actions: solo acciones de GitHub, fijadas a un commit; token de solo lectura por defecto;
# los workflows no pueden aprobar PR; los PR de cualquier persona externa necesitan aprobación para ejecutarse.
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

# main: sin force push ni borrado; los PR necesitan la revisión del code owner y que pase el CI.
# enforce_admins es false: el dueño puede seguir subiendo directamente.
gh api -X PUT "$R/branches/main/protection" --input - <<'JSON'
{"required_status_checks": {"strict": false,
                            "contexts": ["Tests (Linux)", "Secrets (gitleaks)", "IPA (macOS)"]},
 "enforce_admins": false,
 "required_pull_request_reviews": {"require_code_owner_reviews": true, "required_approving_review_count": 1},
 "restrictions": null, "allow_force_pushes": false, "allow_deletions": false}
JSON

# Etiquetas de versión (v*): no se pueden mover ni borrar, para que una versión publicada no cambie
# de commit a escondidas.
gh api -X POST "$R/rulesets" --input - <<'JSON'
{"name": "Etiquetas de versión", "target": "tag", "enforcement": "active",
 "conditions": {"ref_name": {"include": ["refs/tags/v*"], "exclude": []}},
 "rules": [{"type": "deletion"}, {"type": "update"}, {"type": "non_fast_forward"}]}
JSON

gh api "$R" --jq '{visibility, security_and_analysis}'
