#!/usr/bin/env bash
#
# One-time GitHub settings for this repository. Run it on your own machine with
# the GitHub CLI signed in as the repository owner:
#
#   gh auth login
#   bash scripts/configure-repo.sh
#
# Safe to run again; every call sets a value instead of adding one.
set -euo pipefail

REPO="${REPO:-sluhtie/ptero-update-script}"
r="repos/${REPO}"

echo "==> Description, homepage and features"
gh api -X PATCH "$r" \
    -f description="PteroKit: install, update and upgrade Pterodactyl Panel & Wings (1.x and 2.x) with one Bash script. Backups, rollback, Ubuntu & Debian." \
    -f homepage="https://github.com/${REPO}/tree/main/docs" \
    -F has_issues=true -F has_wiki=false -F has_projects=false -F has_discussions=true \
    -F delete_branch_on_merge=true -F allow_auto_merge=true -F allow_update_branch=true \
    -F allow_squash_merge=true -F allow_merge_commit=true -F allow_rebase_merge=false \
    -f squash_merge_commit_title=PR_TITLE -f squash_merge_commit_message=PR_BODY >/dev/null

echo "==> Topics"
topics=(pterodactyl pterodactyl-panel pterodactyl-wings pterodactyl-installer pterodactyl-upgrade wings
        game-server game-server-panel installer bash shell-script automation ubuntu debian linux
        self-hosted nginx lets-encrypt)
args=(); for t in "${topics[@]}"; do args+=(-f "names[]=$t"); done
gh api -X PUT "$r/topics" "${args[@]}" >/dev/null

echo "==> Security features"
gh api -X PUT "$r/private-vulnerability-reporting" >/dev/null
gh api -X PUT "$r/vulnerability-alerts" >/dev/null
gh api -X PUT "$r/automated-security-fixes" >/dev/null
gh api -X PATCH "$r" --input - >/dev/null <<'JSON'
{"security_and_analysis": {"secret_scanning": {"status": "enabled"},
                           "secret_scanning_push_protection": {"status": "enabled"}}}
JSON

echo "==> Actions: read-only token by default, PRs from Actions allowed (Dependabot)"
gh api -X PUT "$r/actions/permissions/workflow" \
    -f default_workflow_permissions=read -F can_approve_pull_request_reviews=false >/dev/null

echo "==> Ruleset for main: no force pushes or deletion, Lint must pass"
existing="$(gh api "$r/rulesets" --jq '.[] | select(.name == "main") | .id')"
method=POST; path="$r/rulesets"
[[ -n $existing ]] && { method=PUT; path="$r/rulesets/$existing"; }
gh api -X "$method" "$path" --input - >/dev/null <<'JSON'
{
  "name": "main",
  "target": "branch",
  "enforcement": "active",
  "conditions": {"ref_name": {"include": ["~DEFAULT_BRANCH"], "exclude": []}},
  "bypass_actors": [{"actor_id": 5, "actor_type": "RepositoryRole", "bypass_mode": "always"}],
  "rules": [
    {"type": "deletion"},
    {"type": "non_fast_forward"},
    {"type": "required_status_checks",
     "parameters": {"strict_required_status_checks_policy": false,
                    "required_status_checks": [{"context": "ShellCheck"}, {"context": "Docs links"}]}}
  ]
}
JSON

echo
echo "Done. Two things the API cannot do, set them in the browser:"
echo "  1. Social preview: https://github.com/${REPO}/settings -> Social preview -> upload assets/social-preview.png"
echo "  2. Sidebar: on the repo page click the gear next to 'About' and tick 'Releases' and 'Packages' as you like."
