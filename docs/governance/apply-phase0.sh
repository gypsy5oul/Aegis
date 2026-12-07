#!/usr/bin/env bash
# Aegis Phase 0 governance settings (docs/plan/github-governance.md §2 and §2a).
#
# Run by the repository ADMINISTRATOR, never by an agent (github-governance.md §5).
# Targets gypsy5oul/Aegis only. The default mode is a non-mutating dry run.
#
#   bash docs/governance/apply-phase0.sh             # dry run: inspect and report
#   bash docs/governance/apply-phase0.sh --apply     # apply missing settings, then verify
#   bash docs/governance/apply-phase0.sh --verify    # verify only; exit 2 if not compliant
#
# Guarantees:
#   - Checks the authenticated account, the repository's immutable ID, its name,
#     the default branch and admin permission before reading anything else.
#   - Idempotent. It reads current settings first and changes only what is missing.
#   - Never weakens. Where an existing value is stricter it is kept, and only
#     enable or tighten calls are made. It never deletes rulesets, branches, tags,
#     classic branch protection, secrets or runners. Other rulesets are left untouched.
#   - Never prints credentials. It does not call `gh auth token` or `gh auth status`,
#     and it does not use `set -x`.
#   - Does not push commits. P0-5 (CODEOWNERS commit) and P0-8 (direct-push refusal)
#     are manual human steps, printed at the end.
#
# Requires: bash 4+, GitHub CLI (gh) authenticated as the repository administrator, jq.

set -Eeuo pipefail
umask 077

readonly OWNER="gypsy5oul"
readonly REPO="Aegis"
readonly FULL_NAME="gypsy5oul/Aegis"
readonly REPO_ID="1484552480"
readonly DEFAULT_BRANCH="main"
readonly MAIN_RULESET="aegis-main-phase0"
readonly TAG_RULESET="aegis-tags-v-phase0"
readonly API_VERSION="2022-11-28"
readonly ADMIN_ROLE_ID=5        # GitHub's built-in "Repository admin" role for bypass lists
export GH_HOST="github.com"     # never follow GH_HOST or a GH_REPO from the environment
unset GH_REPO || true
export GH_PROMPT_DISABLED=1 GH_NO_UPDATE_NOTIFIER=1 NO_COLOR=1

MODE="dry-run"
case "${1:-}" in
  ""|--dry-run) MODE="dry-run" ;;
  --apply)      MODE="apply" ;;
  --verify)     MODE="verify" ;;
  -h|--help)    sed -n '2,24p' "$0"; exit 0 ;;
  *) echo "unknown argument: $1 (use --dry-run, --apply or --verify)" >&2; exit 64 ;;
esac
[[ $# -le 1 ]] || { echo "too many arguments" >&2; exit 64; }

R="repos/${OWNER}/${REPO}"
declare -a REPORT=()
NONCOMPLIANT=0
UNSUPPORTED=0

say()   { printf '%s\n' "$*"; }
row()   { REPORT+=("$(printf '%-6s %-11s %s' "$1" "$2" "$3")"); }  # id, status, detail
die()   { printf 'ABORT: %s\n' "$*" >&2; exit 1; }

command -v gh >/dev/null || die "GitHub CLI (gh) is not installed"
command -v jq >/dev/null || die "jq is not installed"

# api_get PATH -> prints body on success; returns 0 ok, 4 not found, 3 forbidden/unsupported, 1 other.
# Error text from gh is kept local and never echoed wholesale (it carries no token,
# but only the HTTP status is needed).
api_get() {
  local out err rc=0
  err="$(mktemp)"
  out="$(gh api -H "Accept: application/vnd.github+json" -H "X-GitHub-Api-Version: ${API_VERSION}" "$1" 2>"$err")" || rc=$?
  if [[ $rc -eq 0 ]]; then rm -f "$err"; printf '%s' "$out"; return 0; fi
  if grep -q 'HTTP 404' "$err"; then rm -f "$err"; return 4; fi
  if grep -Eq 'HTTP 40[13]|HTTP 422|Upgrade to GitHub' "$err"; then rm -f "$err"; return 3; fi
  rm -f "$err"; return 1
}

# api_write METHOD PATH [JSON] -> dry-run prints the intended call; apply performs it.
api_write() {
  local method="$1" path="$2" body="${3:-}" err rc=0
  if [[ "$MODE" != "apply" ]]; then
    say "  WOULD ${method} /${path}${body:+ $(jq -c . <<<"$body")}"
    return 0
  fi
  err="$(mktemp)"
  if [[ -n "$body" ]]; then
    gh api -X "$method" -H "Accept: application/vnd.github+json" -H "X-GitHub-Api-Version: ${API_VERSION}" \
      "$path" --input - <<<"$body" >/dev/null 2>"$err" || rc=$?
  else
    gh api -X "$method" -H "Accept: application/vnd.github+json" -H "X-GitHub-Api-Version: ${API_VERSION}" \
      "$path" >/dev/null 2>"$err" || rc=$?
  fi
  if [[ $rc -ne 0 ]]; then
    say "  FAILED ${method} /${path}: $(grep -o 'HTTP [0-9]\{3\}[^(]*' "$err" | head -1)"
    rm -f "$err"; return 1
  fi
  rm -f "$err"; say "  APPLIED ${method} /${path}"; return 0
}

# ---------------------------------------------------------------------------
say "== Aegis Phase 0 governance (${MODE}) =="

# 1. Identity --------------------------------------------------------------
LOGIN="$(api_get user | jq -r '.login // empty')" || die "cannot read the authenticated user"
[[ -n "$LOGIN" ]] || die "not authenticated with gh"
say "authenticated account: ${LOGIN}"

REPO_JSON="$(api_get "$R")" || die "cannot read ${FULL_NAME}"
[[ "$(jq -r '.id' <<<"$REPO_JSON")" == "$REPO_ID" ]] || die "repository ID mismatch: refusing to act on anything but ${FULL_NAME} (${REPO_ID})"
[[ "$(jq -r '.full_name' <<<"$REPO_JSON")" == "$FULL_NAME" ]] || die "repository name mismatch"
[[ "$(jq -r '.default_branch' <<<"$REPO_JSON")" == "$DEFAULT_BRANCH" ]] || die "default branch is not ${DEFAULT_BRANCH}"
[[ "$(jq -r '.archived' <<<"$REPO_JSON")" == "false" ]] || die "repository is archived"
IS_ADMIN="$(jq -r '.permissions.admin // false' <<<"$REPO_JSON")"
if [[ "$IS_ADMIN" != "true" ]]; then
  [[ "$MODE" == "apply" ]] && die "${LOGIN} is not an administrator of ${FULL_NAME}"
  say "WARNING: ${LOGIN} is not an administrator; some settings will read as unknown"
fi

# 2. Visibility and plan ---------------------------------------------------
VISIBILITY="$(jq -r '.visibility' <<<"$REPO_JSON")"
OWNER_TYPE="$(jq -r '.owner.type' <<<"$REPO_JSON")"
PLAN="$(api_get user | jq -r '.plan.name // "unknown"' 2>/dev/null || echo unknown)"
say "repository: ${FULL_NAME} id=${REPO_ID} visibility=${VISIBILITY} owner_type=${OWNER_TYPE} plan=${PLAN}"
PAID_ONLY=0
if [[ "$VISIBILITY" != "public" ]]; then
  # Rulesets on private user-owned repos need GitHub Pro; secret scanning and push
  # protection on private repos need GitHub Secret Protection (organisation, paid).
  if [[ "$OWNER_TYPE" == "User" && "$PLAN" == "free" ]]; then PAID_ONLY=1; fi
  say "NOTE: repository is not public; some settings may be unavailable on this plan"
fi

# 3. Main branch ruleset (P0-1, D-A) --------------------------------------
say "-- P0-1 main ruleset"
RULESETS="$(api_get "${R}/rulesets?includes_parents=false&per_page=100")" || RULESETS="[]"
MAIN_ID="$(jq -r --arg n "$MAIN_RULESET" '.[] | select(.name==$n and .target=="branch") | .id' <<<"$RULESETS" | head -1)"
OTHER="$(jq -r --arg n "$MAIN_RULESET" --arg t "$TAG_RULESET" '[.[] | select(.name!=$n and .name!=$t) | "\(.name)(\(.target),\(.enforcement))"] | join(", ")' <<<"$RULESETS")"
[[ -n "$OTHER" ]] && say "  other rulesets left untouched: ${OTHER}"

EXISTING_MAIN='{}'
if [[ -n "$MAIN_ID" ]]; then EXISTING_MAIN="$(api_get "${R}/rulesets/${MAIN_ID}")" || EXISTING_MAIN='{}'; fi

# Desired: merge with any existing ruleset of the same name, keeping the stricter value.
DESIRED_MAIN="$(jq -c --arg name "$MAIN_RULESET" '
  def pr: ((.rules // []) | map(select(.type=="pull_request")) | .[0].parameters) // {};
  (pr) as $p
  | {
      name: $name,
      target: "branch",
      enforcement: "active",
      bypass_actors: [],
      conditions: { ref_name: {
        include: ((((.conditions.ref_name.include) // []) + ["~DEFAULT_BRANCH"]) | unique),
        exclude: ((.conditions.ref_name.exclude) // [])
      }},
      rules: (
        ((.rules // []) | map(select(.type != "pull_request" and .type != "deletion" and .type != "non_fast_forward")))
        + [ {type: "deletion"}, {type: "non_fast_forward"},
            {type: "pull_request", parameters: (($p | del(.required_reviewers)) + {
              required_approving_review_count: ([($p.required_approving_review_count // 0), 0] | max),
              dismiss_stale_reviews_on_push: true,
              require_code_owner_review: ($p.require_code_owner_review // false),
              require_last_push_approval: ($p.require_last_push_approval // false),
              required_review_thread_resolution: true
            })} ]
      )
    }' <<<"$EXISTING_MAIN")"

main_compliant() {  # $1 = ruleset JSON
  jq -e '
    .enforcement=="active" and ((.bypass_actors // []) | length)==0
    and ((.conditions.ref_name.include // []) | index("~DEFAULT_BRANCH") != null or index("refs/heads/main") != null)
    and ((["deletion","non_fast_forward","pull_request"] - [.rules[].type]) | length)==0
    and ((.rules[] | select(.type=="pull_request") | .parameters
          | .dismiss_stale_reviews_on_push and .required_review_thread_resolution) // false)
  ' <<<"$1" >/dev/null 2>&1
}

if [[ -n "$MAIN_ID" ]] && main_compliant "$EXISTING_MAIN"; then
  row P0-1 OK "ruleset ${MAIN_RULESET} (id ${MAIN_ID}) active, empty bypass, PR + no force push + no deletion"
elif [[ $PAID_ONLY -eq 1 ]]; then
  row P0-1 UNSUPPORTED "rulesets on a private user repository need GitHub Pro"; UNSUPPORTED=1
elif [[ "$MODE" == "verify" ]]; then
  row P0-1 MISSING "ruleset ${MAIN_RULESET} absent or not compliant"; NONCOMPLIANT=1
elif [[ -n "$MAIN_ID" ]]; then
  api_write PUT "${R}/rulesets/${MAIN_ID}" "$DESIRED_MAIN" || NONCOMPLIANT=1
  row P0-1 CHANGE "tighten ruleset ${MAIN_RULESET}"
else
  api_write POST "${R}/rulesets" "$DESIRED_MAIN" || NONCOMPLIANT=1
  row P0-1 CHANGE "create ruleset ${MAIN_RULESET}"
fi

# 4. Tag ruleset (P0-2) ----------------------------------------------------
say "-- P0-2 tag ruleset"
TAG_ID="$(jq -r --arg n "$TAG_RULESET" '.[] | select(.name==$n and .target=="tag") | .id' <<<"$RULESETS" | head -1)"
EXISTING_TAG='{}'
if [[ -n "$TAG_ID" ]]; then EXISTING_TAG="$(api_get "${R}/rulesets/${TAG_ID}")" || EXISTING_TAG='{}'; fi
DESIRED_TAG="$(jq -c --arg name "$TAG_RULESET" --argjson admin "$ADMIN_ROLE_ID" '
  ( if has("bypass_actors")
      then [ (.bypass_actors // [])[] | select(.actor_type=="RepositoryRole" and .actor_id==$admin) ]   # only ever narrows
      else [ {actor_id: $admin, actor_type: "RepositoryRole", bypass_mode: "always"} ] end ) as $bypass
  | {
      name: $name, target: "tag", enforcement: "active", bypass_actors: $bypass,
      conditions: { ref_name: {
        include: ((((.conditions.ref_name.include) // []) + ["refs/tags/v*"]) | unique),
        exclude: ((.conditions.ref_name.exclude) // [])
      }},
      rules: ( ((.rules // []) | map(select(.type as $t | ["creation","update","deletion","non_fast_forward"] | index($t) | not)))
               + [ {type:"creation"}, {type:"update"}, {type:"deletion"}, {type:"non_fast_forward"} ] )
    }' <<<"$EXISTING_TAG")"
tag_compliant() {
  jq -e --argjson admin "$ADMIN_ROLE_ID" '
    .enforcement=="active"
    and ((.conditions.ref_name.include // []) | index("refs/tags/v*") != null)
    and ((["creation","update","deletion","non_fast_forward"] - [.rules[].type]) | length)==0
    and ([(.bypass_actors // [])[] | select(.actor_type!="RepositoryRole" or .actor_id!=$admin)] | length)==0
  ' <<<"$1" >/dev/null 2>&1
}
if [[ -n "$TAG_ID" ]] && tag_compliant "$EXISTING_TAG"; then
  row P0-2 OK "ruleset ${TAG_RULESET} (id ${TAG_ID}) active; bypass limited to Repository admin"
elif [[ $PAID_ONLY -eq 1 ]]; then
  row P0-2 UNSUPPORTED "rulesets on a private user repository need GitHub Pro"; UNSUPPORTED=1
elif [[ "$MODE" == "verify" ]]; then
  row P0-2 MISSING "ruleset ${TAG_RULESET} absent or not compliant"; NONCOMPLIANT=1
elif [[ -n "$TAG_ID" ]]; then
  api_write PUT "${R}/rulesets/${TAG_ID}" "$DESIRED_TAG" || NONCOMPLIANT=1
  row P0-2 CHANGE "tighten ruleset ${TAG_RULESET}"
else
  api_write POST "${R}/rulesets" "$DESIRED_TAG" || { NONCOMPLIANT=1; say "  if the bypass role is rejected on this account type, record P0-2 as UNSUPPORTED; do not drop the bypass silently"; }
  row P0-2 CHANGE "create ruleset ${TAG_RULESET}"
fi

# 5. Code security (P0-3): enable only -------------------------------------
say "-- P0-3 code security"
SA="$(jq -c '.security_and_analysis // null' <<<"$REPO_JSON")"
for feat in secret_scanning secret_scanning_push_protection; do
  st="$(jq -r --arg f "$feat" 'if . == null then "unknown" else (.[$f].status // "unknown") end' <<<"$SA")"
  if [[ "$st" == "enabled" ]]; then row P0-3 OK "${feat} enabled"
  elif [[ $PAID_ONLY -eq 1 ]]; then row P0-3 UNSUPPORTED "${feat} on a private user repository needs GitHub Secret Protection"; UNSUPPORTED=1
  elif [[ "$MODE" == "verify" ]]; then row P0-3 MISSING "${feat} ${st}"; NONCOMPLIANT=1
  else api_write PATCH "$R" "{\"security_and_analysis\":{\"${feat}\":{\"status\":\"enabled\"}}}" || NONCOMPLIANT=1
       row P0-3 CHANGE "enable ${feat} (was ${st})"
  fi
done

rc=0; api_get "${R}/vulnerability-alerts" >/dev/null || rc=$?
case $rc in
  0) row P0-3 OK "Dependabot alerts enabled" ;;
  4) if [[ "$MODE" == "verify" ]]; then row P0-3 MISSING "Dependabot alerts disabled"; NONCOMPLIANT=1
     else api_write PUT "${R}/vulnerability-alerts" || NONCOMPLIANT=1; row P0-3 CHANGE "enable Dependabot alerts"; fi ;;
  *) row P0-3 UNKNOWN "Dependabot alerts status not readable"; NONCOMPLIANT=1 ;;
esac

PVR="$(api_get "${R}/private-vulnerability-reporting" | jq -r '.enabled // false' 2>/dev/null || echo unknown)"
if [[ "$PVR" == "true" ]]; then row P0-3 OK "private vulnerability reporting enabled"
elif [[ "$MODE" == "verify" ]]; then row P0-3 MISSING "private vulnerability reporting ${PVR}"; NONCOMPLIANT=1
else api_write PUT "${R}/private-vulnerability-reporting" || NONCOMPLIANT=1; row P0-3 CHANGE "enable private vulnerability reporting"
fi

# 6. Repository merge options: auto-merge off --------------------------------
if [[ "$(jq -r '.allow_auto_merge' <<<"$REPO_JSON")" == "false" ]]; then row REPO OK "auto-merge disabled"
elif [[ "$MODE" == "verify" ]]; then row REPO MISSING "auto-merge enabled"; NONCOMPLIANT=1
else api_write PATCH "$R" '{"allow_auto_merge":false}' || NONCOMPLIANT=1; row REPO CHANGE "disable auto-merge"
fi

# 7. Actions policy (P0-4) -------------------------------------------------
say "-- P0-4 actions policy"
AP="$(api_get "${R}/actions/permissions")" || AP=""
if [[ -z "$AP" ]]; then
  row P0-4 UNKNOWN "actions permissions not readable"; NONCOMPLIANT=1
else
  enabled="$(jq -r '.enabled' <<<"$AP")"; allowed="$(jq -r '.allowed_actions // "none"' <<<"$AP")"
  pin="$(jq -r 'if has("sha_pinning_required") then (.sha_pinning_required|tostring) else "unsupported" end' <<<"$AP")"
  if [[ "$enabled" != "true" ]]; then
    row P0-4 MANUAL "Actions are disabled (stricter). A02 CI needs them; enabling is an owner decision, not changed here"
  else
    case "$allowed" in
      local_only) row P0-4 OK "allowed actions: local_only (stricter than required; A02 CI needs GitHub-owned actions — owner decision)" ;;
      selected)
        SEL="$(api_get "${R}/actions/permissions/selected-actions" || echo '{}')"
        row P0-4 OK "allowed actions: selected (list preserved: github_owned=$(jq -r '.github_owned_allowed' <<<"$SEL"), verified=$(jq -r '.verified_allowed' <<<"$SEL"), patterns=$(jq -r '(.patterns_allowed // []) | length' <<<"$SEL"))" ;;
      *)
        if [[ "$MODE" == "verify" ]]; then row P0-4 MISSING "allowed actions: ${allowed}"; NONCOMPLIANT=1
        else
          api_write PUT "${R}/actions/permissions" '{"enabled":true,"allowed_actions":"selected"}' || NONCOMPLIANT=1
          api_write PUT "${R}/actions/permissions/selected-actions" '{"github_owned_allowed":true,"verified_allowed":false,"patterns_allowed":[]}' || NONCOMPLIANT=1
          row P0-4 CHANGE "allowed actions ${allowed} -> selected (GitHub-owned only)"
        fi ;;
    esac
    if [[ "$pin" == "true" ]]; then row P0-4 OK "full-SHA pinning required"
    elif [[ "$pin" == "unsupported" ]]; then row P0-4 UNSUPPORTED "SHA-pinning policy not offered by the API for this repository; enforced by review instead"; UNSUPPORTED=1
    elif [[ "$MODE" == "verify" ]]; then row P0-4 MISSING "full-SHA pinning not required"; NONCOMPLIANT=1
    else
      cur_allowed="$allowed"; [[ "$cur_allowed" == "all" ]] && cur_allowed="selected"
      if api_write PUT "${R}/actions/permissions" "{\"enabled\":true,\"allowed_actions\":\"${cur_allowed}\",\"sha_pinning_required\":true}"; then
        row P0-4 CHANGE "require full-SHA pinning"
      else UNSUPPORTED=1; row P0-4 UNSUPPORTED "SHA-pinning rejected by the API"; fi
    fi
  fi
fi

WF="$(api_get "${R}/actions/permissions/workflow")" || WF=""
if [[ -z "$WF" ]]; then row P0-4 UNKNOWN "workflow token permissions not readable"; NONCOMPLIANT=1
elif [[ "$(jq -r '.default_workflow_permissions' <<<"$WF")" == "read" && "$(jq -r '.can_approve_pull_request_reviews' <<<"$WF")" == "false" ]]; then
  row P0-4 OK "GITHUB_TOKEN default read; Actions cannot approve PRs"
elif [[ "$MODE" == "verify" ]]; then row P0-4 MISSING "workflow token permissions too broad"; NONCOMPLIANT=1
else api_write PUT "${R}/actions/permissions/workflow" '{"default_workflow_permissions":"read","can_approve_pull_request_reviews":false}' || NONCOMPLIANT=1
     row P0-4 CHANGE "GITHUB_TOKEN default read; Actions cannot approve PRs"
fi

rc=0; FORK="$(api_get "${R}/actions/permissions/fork-pr-contributor-approval")" || rc=$?
if [[ $rc -eq 4 ]]; then row P0-4 UNSUPPORTED "fork PR approval policy not offered by the API here; set it on the Actions settings page"; UNSUPPORTED=1
elif [[ $rc -ne 0 ]]; then row P0-4 UNKNOWN "fork PR approval policy not readable"; NONCOMPLIANT=1
elif [[ "$(jq -r '.approval_policy' <<<"$FORK")" == "all_external_contributors" ]]; then row P0-4 OK "fork PR workflows need approval for all external contributors"
elif [[ "$MODE" == "verify" ]]; then row P0-4 MISSING "fork PR approval policy $(jq -r '.approval_policy' <<<"$FORK")"; NONCOMPLIANT=1
else api_write PUT "${R}/actions/permissions/fork-pr-contributor-approval" '{"approval_policy":"all_external_contributors"}' || NONCOMPLIANT=1
     row P0-4 CHANGE "fork PR approval: all external contributors"
fi

# 8. Read-only inventory (counts only, never values) ------------------------
say "-- inventory (read-only)"
for ep in actions/secrets actions/variables actions/runners environments; do
  n="$(api_get "${R}/${ep}" | jq -r '.total_count // "?"' 2>/dev/null || echo "not readable")"
  row INV INFO "${ep}: ${n}"
done
row INV INFO "merge methods: merge=$(jq -r .allow_merge_commit <<<"$REPO_JSON") squash=$(jq -r .allow_squash_merge <<<"$REPO_JSON") rebase=$(jq -r .allow_rebase_merge <<<"$REPO_JSON") (unchanged)"

# 9. CODEOWNERS (P0-5) and code-owner review (P0-6) — not changed by this script
say "-- P0-5 / P0-6"
rc=0; CO="$(api_get "${R}/contents/.github/CODEOWNERS?ref=${DEFAULT_BRANCH}")" || rc=$?
if [[ $rc -eq 0 ]]; then
  CO_SHA="$(jq -r '.sha' <<<"$CO")"
  PROP_SHA="$(api_get "${R}/contents/docs/governance/CODEOWNERS.proposed?ref=${DEFAULT_BRANCH}" | jq -r '.sha' 2>/dev/null || echo none)"
  ERRS="$(api_get "${R}/codeowners/errors?ref=${DEFAULT_BRANCH}" | jq -r '.errors | length' 2>/dev/null || echo "?")"
  row P0-5 OK ".github/CODEOWNERS on main (matches proposal: $([[ "$CO_SHA" == "$PROP_SHA" ]] && echo yes || echo no); syntax errors: ${ERRS})"
else
  row P0-5 MANUAL "no .github/CODEOWNERS on main: copy docs/governance/CODEOWNERS.proposed in a human-authored PR"
  NONCOMPLIANT=1
fi
row P0-6 DEFERRED "Require review from Code Owners stays OFF while §2a applies (D-A); not changed"

# 10. Post-apply verification ---------------------------------------------
if [[ "$MODE" == "apply" ]]; then
  say "-- verification after apply"
  EFFECTIVE="$(api_get "${R}/rules/branches/${DEFAULT_BRANCH}" || echo '[]')"
  for t in deletion non_fast_forward pull_request; do
    if jq -e --arg t "$t" 'map(.type) | index($t) != null' <<<"$EFFECTIVE" >/dev/null; then row VERIFY OK "main effective rule: ${t}"
    else row VERIFY FAIL "main effective rule missing: ${t}"; NONCOMPLIANT=1; fi
  done
  RS2="$(api_get "${R}/rulesets?includes_parents=false&per_page=100" || echo '[]')"
  MID="$(jq -r --arg n "$MAIN_RULESET" '.[] | select(.name==$n) | .id' <<<"$RS2" | head -1)"
  if [[ -n "$MID" ]] && main_compliant "$(api_get "${R}/rulesets/${MID}")"; then row VERIFY OK "${MAIN_RULESET} compliant"; else row VERIFY FAIL "${MAIN_RULESET} not compliant"; NONCOMPLIANT=1; fi
  TID="$(jq -r --arg n "$TAG_RULESET" '.[] | select(.name==$n) | .id' <<<"$RS2" | head -1)"
  if [[ -n "$TID" ]] && tag_compliant "$(api_get "${R}/rulesets/${TID}")"; then row VERIFY OK "${TAG_RULESET} compliant"; else row VERIFY FAIL "${TAG_RULESET} not compliant"; NONCOMPLIANT=1; fi
  R2="$(api_get "$R")"
  for feat in secret_scanning secret_scanning_push_protection; do
    st="$(jq -r --arg f "$feat" '.security_and_analysis[$f].status // "unknown"' <<<"$R2")"
    [[ "$st" == "enabled" ]] && row VERIFY OK "${feat} enabled" || { row VERIFY FAIL "${feat} ${st}"; NONCOMPLIANT=1; }
  done
  say "Re-run with --verify for a clean, read-only compliance report."
fi

# Report --------------------------------------------------------------------
say ""
say "== Report (${MODE}) =="
printf '%s\n' "${REPORT[@]}"
cat <<'EOF'

Manual steps (human only; this script never pushes):
  P0-5  Open a PR that copies docs/governance/CODEOWNERS.proposed to .github/CODEOWNERS,
        authored and merged by the administrator. Record the merge SHA.
  P0-8  GATE (c): from a scratch clone, try to push a throwaway commit straight to main:
          git switch -c p0-8-probe origin/main
          git commit --allow-empty -m "P0-8 probe: must be refused"
          git push origin HEAD:main        # expected: refused by ruleset
        Record the refusal (redacted). If the push is ACCEPTED, stop: protection is not
        active. Revert it through a PR and re-run this script. Delete only the local
        p0-8-probe branch afterwards.
  P0-7  Interim single-maintainer model (§2a): 0 required approvals is intentional.
EOF

if [[ $NONCOMPLIANT -ne 0 && "$MODE" != "dry-run" ]]; then exit 2; fi
if [[ $UNSUPPORTED -ne 0 ]]; then say "Some settings are UNSUPPORTED on this account or plan; record them as such."; fi
exit 0
