#!/usr/bin/env bash
# Aegis Phase 0 governance settings (docs/plan/github-governance.md §2 and §2a).
#
# Run by the repository ADMINISTRATOR, never by an agent (github-governance.md §5).
# Targets gypsy5oul/Aegis only. The default mode is a non-mutating dry run.
#
# Usage:
#   bash docs/governance/apply-phase0.sh             # same as --dry-run: inspect and report
#   bash docs/governance/apply-phase0.sh --dry-run   # non-mutating: inspect and report (exit 0)
#   bash docs/governance/apply-phase0.sh --apply     # apply missing settings, then re-run --verify
#   bash docs/governance/apply-phase0.sh --verify    # read-only compliance check
#   bash docs/governance/apply-phase0.sh --verify --tag-admin-role-id N
#       N (digits only) is the numeric ID of the "Repository admin" role, as read by the
#       administrator from the UI. Without it, any non-empty tag bypass list makes --verify
#       exit 3 ("needs UI evidence: confirm only Repository admin"). With it, the P0-2 row is
#       OK only if every bypass entry has actor_id N.
#   bash docs/governance/apply-phase0.sh --help      # print this header (also -h)
#
# Exit codes:
#   exit 0   dry run finished, or --verify found everything compliant
#   exit 1   aborted (identity, repository or read failure, refused --apply, refused weakening)
#   exit 2   --verify found something non-compliant
#   exit 3   --verify found only UNSUPPORTED rows (NOT a PASS: each needs UI evidence)
#   exit 64  bad command line (unknown argument, two modes, bad --tag-admin-role-id)
#
# Exit 0 means CONFIGURATION COMPLIANCE ONLY (the settings this script checks). It does NOT
# establish RISK-06 or A02 implementation readiness. Readiness is reported separately:
#   - RDY rows, status CLEAR, ATTENTION, BLOCKED, UNKNOWN or ATTEST, counts only. Secret
#     values are never fetched, and secret, runner and environment names are never printed or
#     stored. Rows: repository Actions secrets, environment secrets and Dependabot secrets
#     (ATTENTION if any, RISK-06 B4), self-hosted runners (BLOCKED if any, RISK-06 B1),
#     unreadable or malformed reads (UNKNOWN), and two ATTEST rows that GitHub cannot show:
#     cloud identity (OIDC) trust (RISK-06 B7) and agent-container isolation (RISK-06 Part A).
#     RDY rows never set the non-compliant or unsupported state and never change the exit code.
#   - After the report, two summary lines: "CONFIGURATION COMPLIANCE: " followed by COMPLIANT
#     (exit 0), NON-COMPLIANT (exit 2), COMPLIANT EXCEPT UNSUPPORTED ROWS (NOT A PASS) (exit 3)
#     or NOT EVALUATED (dry run); and "IMPLEMENTATION READINESS: NOT ESTABLISHED", always.
#     An aborted run (exit 1) prints neither. Under --apply the final --verify re-check
#     prints the summary.
#
# Guarantees:
#   - Checks the authenticated account, the repository's immutable ID, its name,
#     the default branch and admin permission before reading anything else.
#   - --apply also refuses unless: stdin is a terminal, CLAUDECODE/CI/GITHUB_ACTIONS
#     are unset, the account is gypsy5oul, and the operator types gypsy5oul/Aegis.
#     These checks only PREVENT ACCIDENTS. They are not a security boundary: an agent
#     that holds an admin credential could bypass them. The real control is that agent
#     and CI environments never hold an admin credential (RISK-06 A2/A5).
#   - Idempotent. It reads current settings first and changes only what is missing.
#   - Never weakens. A ruleset is rewritten only from its freshly read detail, and
#     assert_no_weakening refuses any desired state that is weaker than the existing one.
#     Every existing parameter is kept (required_reviewers included), except that the
#     builders EMPTY bypass_actors and conditions.ref_name.exclude: that is a tightening,
#     not a preservation. Both desired rulesets are built and checked by
#     assert_no_weakening BEFORE the first write, so a refusal can never leave the run
#     half-applied.
#   - Do not edit these settings in the UI while the script runs; a ruleset write is based
#     on an earlier read and would overwrite a concurrent change.
#   - It never deletes rulesets, branches, tags, classic branch protection, secrets or
#     runners. Other rulesets are left untouched.
#   - Never prints credentials. It does not call `gh auth token` or `gh auth status`,
#     does not use `set -x`, and unsets GH_DEBUG and DEBUG so gh cannot log requests.
#   - The tag ruleset is created with an EMPTY bypass list (strictest). An existing bypass
#     list is only ever narrowed (RepositoryRole entries kept, all other kinds dropped).
#     If release tagging needs the "Repository admin" role, add it in the UI (MANUAL P0-2).
#   - Exit 3 from --verify is NOT a PASS: each UNSUPPORTED row needs UI evidence.
#   - P0-4 requires GitHub-owned actions only (selected list: github_owned_allowed true,
#     verified_allowed false, no patterns). This is STRICTER than github-governance P0-4.
#     Approving a third-party action pattern later needs a reviewed change to this script.
#   - P0-5 fails closed and reads everything at ONE resolved commit, never by branch name.
#     It resolves the default branch to MAIN_SHA (branches/main, .commit.sha, 40 lower-case
#     hex), reads git/trees/MAIN_SHA?recursive=1 (truncated must be false) and
#     codeowners/errors?ref=MAIN_SHA, and uses no contents API. No .github/CODEOWNERS entry
#     is MANUAL. OK needs both tree entries (.github/CODEOWNERS and
#     docs/governance/CODEOWNERS.proposed) to be unique blobs, mode 100644, and their blob
#     SHAs to equal each other AND the pinned EXPECTED_CODEOWNERS_BLOB, and the errors
#     response to be exactly one JSON object with an explicit empty errors array. Anything
#     else is REVIEW, non-compliant. Every JSON check on these paths accepts exactly one value.
#   - LOCKSTEP RULE: any change to docs/governance/CODEOWNERS.proposed updates
#     .github/CODEOWNERS and EXPECTED_CODEOWNERS_BLOB in the same reviewed PR. The test
#     harness enforces that the pin equals `git hash-object` of the proposal.
#   - Does not push commits. P0-5 (CODEOWNERS commit) and P0-8 (direct-push refusal)
#     are manual human steps, printed at the end.
#
# Requires: bash 4.2+, GitHub CLI (gh) authenticated as the repository administrator,
# and jq 1.6 or newer (checked at start-up).

if [ -z "${BASH_VERSINFO:-}" ] || [ "${BASH_VERSINFO[0]}" -lt 4 ] ||
   { [ "${BASH_VERSINFO[0]}" -eq 4 ] && [ "${BASH_VERSINFO[1]}" -lt 2 ]; }; then
  echo "ABORT: bash 4.2 or newer is required" >&2; exit 1
fi
set -Eeuo pipefail
umask 077
# Never inherit shadowing functions or request logging that could echo credentials.
unset -f gh jq 2>/dev/null || true
unset GH_DEBUG DEBUG || true

readonly OWNER="gypsy5oul"
readonly REPO="Aegis"
readonly FULL_NAME="gypsy5oul/Aegis"
readonly REPO_ID="1484552480"
readonly DEFAULT_BRANCH="main"
readonly MAIN_RULESET="aegis-main-phase0"
readonly TAG_RULESET="aegis-tags-v-phase0"
readonly API_VERSION="2022-11-28"
# P0-5 pin: git blob SHA of docs/governance/CODEOWNERS.proposed. Update it in lockstep with the
# proposal and .github/CODEOWNERS in one reviewed PR (see the header).
readonly EXPECTED_CODEOWNERS_BLOB="3c27bf0acd12081528efefa631b57565db941bc3"
export GH_HOST="github.com"     # never follow GH_HOST or a GH_REPO from the environment
unset GH_REPO || true
export GH_PROMPT_DISABLED=1 GH_NO_UPDATE_NOTIFIER=1 NO_COLOR=1

SELF="${BASH_SOURCE[0]}"
MODE="dry-run"
R="repos/${OWNER}/${REPO}"
declare -a REPORT=()
declare -a TMPS=()
NONCOMPLIANT=0
UNSUPPORTED=0
REPORT_PRINTED=0
WRITE_RESULT=""
PLAN_GATE=0   # 0 supported, 1 known-unsupported (private + free), 2 unknown
PERM_RESULT=""
TAG_ADMIN_ROLE_ID=""   # set by --tag-admin-role-id N (digits only)

say() { printf '%s\n' "$*"; }
row() { REPORT+=("$(printf '%-6s %-11s %s' "$1" "$2" "$3")"); }  # id, status, detail
die() { printf 'ABORT: %s\n' "$*" >&2; exit 1; }

print_report() {
  REPORT_PRINTED=1
  say ""
  say "== Report (${MODE}) =="
  if [[ ${#REPORT[@]} -gt 0 ]]; then printf '%s\n' "${REPORT[@]}"; fi
}

on_exit() {
  local rc=$?
  if [[ ${#TMPS[@]} -gt 0 ]]; then rm -f "${TMPS[@]}"; fi
  if [[ $REPORT_PRINTED -eq 0 && ${#REPORT[@]} -gt 0 ]]; then
    say ""; say "== PARTIAL report (aborted, exit ${rc}) =="
    printf '%s\n' "${REPORT[@]}"
  fi
  exit "$rc"
}
trap on_exit EXIT
trap 'printf "ERR: unexpected failure near line %s\n" "$LINENO" >&2' ERR

ERRF="$(mktemp)"; TMPS+=("$ERRF")

# api_get PATH -> prints body on success; returns 0 ok, 4 not found, 3 forbidden/unsupported, 1 other.
# gh error text stays in a private temp file; only the HTTP status is inspected.
api_get() {
  local out rc=0
  out="$(gh api -H "Accept: application/vnd.github+json" -H "X-GitHub-Api-Version: ${API_VERSION}" "$1" 2>"$ERRF")" || rc=$?
  if [[ $rc -eq 0 ]]; then printf '%s' "$out"; return 0; fi
  if grep -q 'HTTP 404' "$ERRF"; then return 4; fi
  if grep -Eq 'HTTP 40[13]|HTTP 422|Upgrade to GitHub' "$ERRF"; then return 3; fi
  return 1
}

# classify_write TEXT -> OK is decided by the caller; this maps a failure to UNSUPPORTED or FAILED.
# Only HTTP 422 or 404 whose message clearly says the feature is unavailable is UNSUPPORTED.
classify_write() {
  local code
  code="$(grep -oE 'HTTP [0-9]{3}' <<<"$1" | head -n1 | cut -d' ' -f2 || true)"
  if [[ "$code" == "422" || "$code" == "404" ]] &&
     grep -Eqi "not (available|supported)|unavailable|isn.?t (available|supported)|only available|upgrade to|requires? github (pro|team|enterprise)" <<<"$1"; then
    echo UNSUPPORTED
  else
    echo FAILED
  fi
}

# api_write METHOD PATH [JSON] -> sets WRITE_RESULT to DRY, OK, UNSUPPORTED or FAILED.
api_write() {
  local method="$1" path="$2" body="${3:-}" rc=0 out text
  if [[ "$MODE" != "apply" ]]; then
    WRITE_RESULT="DRY"
    say "  WOULD ${method} /${path}${body:+ $(jq -c . <<<"$body")}"
    return 0
  fi
  if [[ -n "$body" ]]; then
    out="$(gh api -X "$method" -H "Accept: application/vnd.github+json" -H "X-GitHub-Api-Version: ${API_VERSION}" \
      "$path" --input - <<<"$body" 2>"$ERRF")" || rc=$?
  else
    out="$(gh api -X "$method" -H "Accept: application/vnd.github+json" -H "X-GitHub-Api-Version: ${API_VERSION}" \
      "$path" 2>"$ERRF")" || rc=$?
  fi
  if [[ $rc -eq 0 ]]; then WRITE_RESULT="OK"; say "  APPLIED ${method} /${path}"; return 0; fi
  text="$(cat "$ERRF"; printf '%s' "$out")"
  WRITE_RESULT="$(classify_write "$text")"
  say "  ${WRITE_RESULT} ${method} /${path}: $(grep -oE 'HTTP [0-9]{3}' <<<"$text" | head -n1 || true)"
  return 0
}

# do_write ID METHOD PATH BODY DESC -> performs api_write and records a row from its own result.
do_write() {
  local id="$1" method="$2" path="$3" body="$4" desc="$5"
  api_write "$method" "$path" "$body"
  case "$WRITE_RESULT" in
    DRY|OK)      row "$id" CHANGE "$desc" ;;
    UNSUPPORTED) row "$id" UNSUPPORTED "${desc}: API says the feature is unavailable"; UNSUPPORTED=1 ;;
    *)           row "$id" FAILED "${desc}: write failed"; NONCOMPLIANT=1 ;;
  esac
}

plan_gate_row() {  # $1 id, $2 what
  if [[ $PLAN_GATE -eq 1 ]]; then row "$1" UNSUPPORTED "$2 not available: private repository on a free plan"; UNSUPPORTED=1
  else row "$1" UNKNOWN "$2: plan or visibility unknown, support not assumed"; NONCOMPLIANT=1; fi
}

require_id() { [[ "$1" =~ ^[0-9]+$ ]] || die "unexpected ruleset ID format"; }

# No-weakening assertion: existing JSON $1, desired JSON $2. Returns 0 if nothing is weakened.
# On refusal, WEAKEN_WHY holds the comma-separated names of the violated clauses.
WEAKEN_WHY=""
assert_no_weakening() {
  local out
  WEAKEN_WHY=""
  out="$(jq -nc --argjson e "$1" --argjson d "$2" '
    def types: [(.rules // [])[] | .type];
    def prp: ([(.rules // [])[] | select(.type=="pull_request") | .parameters] | .[0]) // {};
    def rule($t): ([(.rules // [])[] | select(.type==$t)] | .[0]) // {};
    def managed: ["pull_request","deletion","non_fast_forward","creation","update"];
    [
      (if ((($e|types) - ($d|types)) | length) == 0 then empty else "rules_dropped" end),
      (if (($d|prp|.required_approving_review_count // 0) >= ($e|prp|.required_approving_review_count // 0)) then empty else "review_count" end),
      (if ([($e|prp) | to_entries[] | select(.value==true) | .key] | map(. as $k | (($d|prp)[$k] == true)) | all) then empty else "bool_true_to_false" end),
      (if ((($e|prp|keys) - ($d|prp|keys)) | length) == 0 then empty else "pr_keys_reduced" end),
      (if ((($e|prp|.required_reviewers // []) - ($d|prp|.required_reviewers // [])) | length) == 0 then empty else "required_reviewers" end),
      (if (($e|prp|has("allowed_merge_methods")) | not)
          or ((($d|prp|.allowed_merge_methods // []) - ($e|prp|.allowed_merge_methods // [])) | length) == 0
       then empty else "merge_methods_widened" end),
      (if ((($d.bypass_actors // []) - ($e.bypass_actors // [])) | length) == 0 then empty else "bypass_widened" end),
      (if ((($e.conditions.ref_name.include // []) - ($d.conditions.ref_name.include // [])) | length) == 0 then empty else "include_dropped" end),
      (if ((($d.conditions.ref_name.exclude // []) - ($e.conditions.ref_name.exclude // [])) | length) == 0 then empty else "exclude_added" end),
      (if (($e.enforcement // "") != "active") or (($d.enforcement // "") == "active") then empty else "enforcement_downgraded" end),
      (if ( ([ ($e.rules // [])[] | select(.type as $t | (managed | index($t)) != null and $t != "pull_request")
               | . as $r | (($d|rule($r.type)).parameters // {}) as $dp
               | ($r.parameters // {}) | to_entries[] | select($dp[.key] != .value) ] | length) == 0
            and ([ ($e|prp) | to_entries[]
               | select((.key | IN("required_approving_review_count","required_reviewers","allowed_merge_methods")) | not)
               | select((.value|type) != "boolean")
               | . as $kv | select((($d|prp)[$kv.key]) != $kv.value) ] | length) == 0 )
       then empty else "managed_params_changed" end),
      (if (([(($e.rules // [])[] | select(.type as $t | managed | index($t) | not))] - ($d.rules // [])) | length) == 0 then empty else "unmanaged_rules_changed" end)
    ]' 2>/dev/null)" || { WEAKEN_WHY="unreadable_input"; return 1; }
  [[ "$out" == "[]" ]] && return 0
  WEAKEN_WHY="$(jq -r 'join(",")' <<<"$out" 2>/dev/null || echo unknown)"
  return 1
}

# Desired-state builders: existing ruleset JSON on $1 -> desired JSON on stdout. Pure functions.
build_desired_main() {
  jq -c --arg name "$MAIN_RULESET" '
    def pr: ((.rules // []) | map(select(.type=="pull_request")) | .[0].parameters) // {};
    (pr) as $p
    | {
        name: $name,
        target: "branch",
        enforcement: "active",
        bypass_actors: [],
        conditions: { ref_name: {
          include: ((((.conditions.ref_name.include) // []) + ["~DEFAULT_BRANCH"]) | unique),
          exclude: []
        }},
        rules: (
          ((.rules // []) | map(select(.type != "pull_request" and .type != "deletion" and .type != "non_fast_forward")))
          + [ {type: "deletion"}, {type: "non_fast_forward"},
              {type: "pull_request", parameters: ($p + {
                required_approving_review_count: ($p.required_approving_review_count // 0),
                dismiss_stale_reviews_on_push: true,
                require_code_owner_review: ($p.require_code_owner_review // false),
                require_last_push_approval: ($p.require_last_push_approval // false),
                required_review_thread_resolution: true
              })} ]
        )
      }' <<<"$1"
}

# Tag ruleset: a new one gets an EMPTY bypass list. An existing bypass list is only narrowed
# (RepositoryRole entries kept; Integration, Team, OrganizationAdmin, DeployKey etc. dropped).
build_desired_tag() {
  jq -c --arg name "$TAG_RULESET" '
    {
      name: $name, target: "tag", enforcement: "active",
      bypass_actors: [ (.bypass_actors // [])[] | select(.actor_type=="RepositoryRole") ],
      conditions: { ref_name: {
        include: ((((.conditions.ref_name.include) // []) + ["refs/tags/v*"]) | unique),
        exclude: []
      }},
      rules: ( ((.rules // []) | map(select(.type as $t | ["creation","update","deletion","non_fast_forward"] | index($t) | not)))
               + [ {type:"creation"}, {type:"update"}, {type:"deletion"}, {type:"non_fast_forward"} ] )
    }' <<<"$1"
}

main_compliant() {  # $1 = ruleset JSON
  jq -e '
    .enforcement=="active" and has("bypass_actors") and (.bypass_actors | length)==0
    and ((.conditions.ref_name.include // []) | (index("~DEFAULT_BRANCH") != null or index("refs/heads/main") != null))
    and ((.conditions.ref_name.exclude // []) | length)==0
    and ((["deletion","non_fast_forward","pull_request"] - [.rules[].type]) | length)==0
    and ((.rules[] | select(.type=="pull_request") | .parameters
          | .dismiss_stale_reviews_on_push and .required_review_thread_resolution) // false)
  ' <<<"$1" >/dev/null 2>&1
}

tag_compliant() {
  jq -e '
    .enforcement=="active" and has("bypass_actors")
    and ((.conditions.ref_name.include // []) | index("refs/tags/v*") != null)
    and ((.conditions.ref_name.exclude // []) | length)==0
    and ((["creation","update","deletion","non_fast_forward"] - [.rules[].type]) | length)==0
    and ([.bypass_actors[] | select(.actor_type!="RepositoryRole")] | length)==0
  ' <<<"$1" >/dev/null 2>&1
}

# P0-2 bypass evidence for a compliant tag ruleset: $1 = ruleset JSON, $2 = ruleset ID.
# An empty list is OK. A non-empty list (RepositoryRole only) is OK only when the administrator
# passed --tag-admin-role-id N and every entry has actor_id N; otherwise it needs UI evidence.
tag_bypass_row() {
  local n ids
  n="$(jq -r '(.bypass_actors // []) | length' <<<"$1")"
  ids="$(jq -r '[(.bypass_actors // [])[].actor_id] | map(tostring) | join(",")' <<<"$1")"
  if [[ "$n" == "0" ]]; then
    row P0-2 OK "ruleset ${TAG_RULESET} (id ${2}) active; bypass list is empty"
  elif [[ -n "$TAG_ADMIN_ROLE_ID" ]] &&
       jq -e --arg n "$TAG_ADMIN_ROLE_ID" '(.bypass_actors // []) | all((.actor_id|tostring)==$n and .actor_type=="RepositoryRole")' <<<"$1" >/dev/null 2>&1; then
    row P0-2 OK "ruleset ${TAG_RULESET} (id ${2}) active; every bypass entry is role id ${TAG_ADMIN_ROLE_ID} (given by --tag-admin-role-id)"
  else
    row P0-2 UNSUPPORTED "ruleset ${TAG_RULESET} (id ${2}) bypass ids: ${ids}; needs UI evidence: confirm only Repository admin"; UNSUPPORTED=1
  fi
}

# Refuse --apply for any account other than the owner.
require_owner_login() { [[ "$1" == "$OWNER" ]] || die "--apply requires the account ${OWNER}"; }

# Page through the ruleset list (100 per page, at most 50 pages). Prints one merged array.
list_rulesets() {
  local page=1 out acc='[]' rc n
  while :; do
    rc=0; out="$(api_get "${R}/rulesets?includes_parents=false&per_page=100&page=${page}")" || rc=$?
    [[ $rc -eq 0 ]] || return "$rc"
    jq -e 'type=="array"' <<<"$out" >/dev/null 2>&1 || return 5
    acc="$(jq -c -s 'add' <<<"${acc}"$'\n'"${out}")"
    n="$(jq 'length' <<<"$out")"
    [[ "$n" -ge 100 ]] || break
    page=$((page+1)); [[ $page -le 50 ]] || return 6
  done
  printf '%s' "$acc"
}

# Pinning read-back: reads the actions PERMISSIONS endpoint (the one that carries sha_pinning_required).
readback_pinning() {
  local rc=0 ap2
  ap2="$(api_get "${R}/actions/permissions")" || rc=$?
  if [[ $rc -eq 0 && "$(jq -r '.sha_pinning_required // false' <<<"$ap2")" == "true" ]]; then
    row P0-4 OK "read-back: full-SHA pinning required"
  else
    row P0-4 FAILED "read-back: full-SHA pinning not confirmed"; NONCOMPLIANT=1
  fi
}

# --- GOV-04 helpers -----------------------------------------------------------
# nn_count BODY KEY -> prints total_count and returns 0 only if BODY is exactly one JSON object whose
# total_count is an integer of at most 9 digits, whose KEY member is an array no longer than
# total_count (so empty when total_count is 0). Anything else returns 1.
nn_count() {
  local n
  n="$(jq -s -er --arg k "$2" '
    .[0] as $o
    | if length==1 and ($o|type)=="object" and ($o.total_count|type)=="number"
         and $o.total_count>=0 and $o.total_count<=999999999 and $o.total_count==($o.total_count|floor)
         and ($o[$k]|type)=="array" and ($o[$k]|length)<=$o.total_count
      then ($o.total_count|floor|tostring) else empty end' <<<"$1" 2>/dev/null)" || return 1
  [[ "$n" =~ ^[0-9]{1,9}$ ]] || return 1
  printf '%s' "$n"
}

# count_read ENDPOINT KEY : shared by the flat secret and runner reads.
# Sets COUNT_RC to 0 (COUNT_N set), 1 (not readable) or 2 (malformed).
COUNT_N=""; COUNT_RC=0
count_read() {
  local rc=0 body
  COUNT_N=""; COUNT_RC=0
  body="$(api_get "${R}/$1")" || rc=$?
  if [[ $rc -ne 0 ]]; then COUNT_RC=1; return 0; fi
  if ! COUNT_N="$(nn_count "$body" "$2")"; then COUNT_RC=2; COUNT_N=""; fi
  return 0
}

# Readiness rows (RDY). Counts only; never names or values. They never touch NONCOMPLIANT or UNSUPPORTED.
readiness_rows() {
  local rc body n
  # Repository Actions secrets
  count_read actions/secrets secrets
  if [[ $COUNT_RC -eq 1 ]]; then row RDY UNKNOWN "repository Actions secrets: not readable"
  elif [[ $COUNT_RC -eq 2 ]]; then row RDY UNKNOWN "repository Actions secrets: malformed response"
  elif [[ "$COUNT_N" == "0" ]]; then row RDY CLEAR "repository Actions secrets: 0"
  else row RDY ATTENTION "repository Actions secrets: ${COUNT_N}; secrets must not exist for agent-reachable workflows (RISK-06 B4)"; fi

  # Environment secrets
  local envs total len names name bad=0 sum=0 read_n=0 k
  rc=0; envs="$(api_get "${R}/environments?per_page=100")" || rc=$?
  if [[ $rc -ne 0 ]]; then row RDY UNKNOWN "environment secrets: environment list not readable"
  elif ! total="$(nn_count "$envs" environments)" ||
       ! jq -s -e 'length==1 and (.[0].environments | all(.[]; type=="object" and (.name|type)=="string"
            and (.name|length)>0 and .name!="." and .name!=".."))' <<<"$envs" >/dev/null 2>&1; then
    row RDY UNKNOWN "environment secrets: malformed environment list"
  else
    len="$(jq -s -r '.[0].environments|length' <<<"$envs")"
    if [[ "$total" -gt "$len" ]]; then
      row RDY UNKNOWN "environment secrets: list incomplete (${len} of ${total} environments returned)"
    elif [[ "$len" -eq 0 ]]; then
      row RDY CLEAR "environment secrets: no environments"
    else
      mapfile -t names < <(jq -s -r '.[0].environments[].name | @uri' <<<"$envs")
      if [[ ${#names[@]} -ne $len ]]; then
        row RDY UNKNOWN "environment secrets: environment names could not all be read"
      else
        for name in "${names[@]}"; do
          rc=0; body="$(api_get "${R}/environments/${name}/secrets")" || rc=$?
          if [[ $rc -ne 0 ]] || ! n="$(nn_count "$body" secrets)"; then bad=$((bad+1)); else sum=$((sum+n)); read_n=$((read_n+1)); fi
        done
        k="$len"
        if [[ $sum -gt 0 ]]; then
          row RDY ATTENTION "environment secrets: ${sum} across ${read_n} readable environment(s); secrets must not exist for agent-reachable workflows (RISK-06 B4)"
        fi
        if [[ $bad -gt 0 ]]; then
          row RDY UNKNOWN "environment secrets: ${bad} of ${k} environment(s) not readable or malformed"
        elif [[ $sum -eq 0 && $read_n -eq $len ]]; then
          row RDY CLEAR "environment secrets: 0 across ${k} environment(s)"
        fi
      fi
    fi
  fi

  # Dependabot secrets
  count_read dependabot/secrets secrets
  if [[ $COUNT_RC -eq 1 ]]; then row RDY UNKNOWN "Dependabot secrets: not readable"
  elif [[ $COUNT_RC -eq 2 ]]; then row RDY UNKNOWN "Dependabot secrets: malformed response"
  elif [[ "$COUNT_N" == "0" ]]; then row RDY CLEAR "Dependabot secrets: 0"
  else row RDY ATTENTION "Dependabot secrets: ${COUNT_N}; secrets must not exist for agent-reachable workflows (RISK-06 B4)"; fi

  # Self-hosted runners
  count_read actions/runners runners
  if [[ $COUNT_RC -eq 1 ]]; then row RDY UNKNOWN "self-hosted runners: not readable"
  elif [[ $COUNT_RC -eq 2 ]]; then row RDY UNKNOWN "self-hosted runners: malformed response"
  elif [[ "$COUNT_N" == "0" ]]; then row RDY CLEAR "self-hosted runners: 0"
  else row RDY BLOCKED "self-hosted runners: ${COUNT_N}; agent-reachable workflows must not run on self-hosted runners (RISK-06 B1)"; fi

  row RDY ATTEST "cloud identity (OIDC) trust cannot be verified from GitHub; owner must attest that no cloud trust policy accepts this repository (RISK-06 B7)"
  row RDY ATTEST "RISK-06 Part A: agent-container isolation cannot be verified from GitHub; owner must attest it"
}

# Summary lines, printed after the report. $1 = compliance state text.
print_summary() {
  say ""
  say "CONFIGURATION COMPLIANCE: $1"
  say "IMPLEMENTATION READINESS: NOT ESTABLISHED"
  say "Exit status reflects configuration compliance only; it does not establish RISK-06 or A02 readiness."
}

# tree_entry TREEJSON PATH -> prints the blob SHA. Returns 0 for exactly one entry that is a regular
# blob (type blob, mode 100644) with a 40-hex lower-case sha; 1 if there is no entry at PATH; 2 otherwise.
tree_entry() {
  local n sha
  n="$(jq -r --arg p "$2" '[.tree[] | select(type=="object" and .path==$p)] | length' <<<"$1" 2>/dev/null)" || return 2
  [[ "$n" == "0" ]] && return 1
  [[ "$n" == "1" ]] || return 2
  sha="$(jq -er --arg p "$2" '[.tree[] | select(type=="object" and .path==$p)][0]
    | select(.type=="blob" and .mode=="100644" and (.sha|type)=="string" and (.sha|test("\\A[0-9a-f]{40}\\z"))) | .sha' <<<"$1" 2>/dev/null)" || return 2
  printf '%s' "$sha"
}

# Sourcing (tests) stops here: functions only, no flow.
if [[ "$SELF" != "$0" ]]; then return 0; fi

# ---------------------------------------------------------------------------
MODE_SEEN=0
while [[ $# -gt 0 ]]; do
  case "$1" in
    --dry-run|--apply|--verify)
      [[ $MODE_SEEN -eq 0 ]] || { echo "too many arguments" >&2; exit 64; }
      MODE_SEEN=1; MODE="${1#--}"; shift ;;
    --tag-admin-role-id)
      [[ $# -ge 2 && "$2" =~ ^[0-9]+$ ]] || { echo "--tag-admin-role-id needs a numeric role ID (digits only)" >&2; exit 64; }
      TAG_ADMIN_ROLE_ID="$2"; shift 2 ;;
    -h|--help)    awk 'NR>1 && /^#/{print; next} NR>1{exit}' "$SELF"; exit 0 ;;
    *) echo "unknown argument: $1 (use --dry-run, --apply, --verify, --tag-admin-role-id N)" >&2; exit 64 ;;
  esac
done

command -v gh >/dev/null || die "GitHub CLI (gh) is not installed"
command -v jq >/dev/null || die "jq is not installed"
JQ_VER="$(jq --version 2>/dev/null || true)"
if [[ "$JQ_VER" =~ ^jq-([0-9]+)\.([0-9]+) ]] && { [[ ${BASH_REMATCH[1]} -gt 1 ]] || [[ ${BASH_REMATCH[2]} -ge 6 ]]; }; then :
else die "jq 1.6 or newer is required (found: ${JQ_VER:-unknown})"; fi

if [[ "$MODE" == "apply" ]]; then
  for v in CLAUDECODE CI GITHUB_ACTIONS; do
    [[ ! -v "$v" ]] || die "--apply refused: ${v} is set (agent or CI context). Run it by hand as the administrator."
  done
  [[ -t 0 ]] || die "--apply refused: stdin is not an interactive terminal"
fi

say "== Aegis Phase 0 governance (${MODE}) =="

# 1. Identity --------------------------------------------------------------
USER_JSON="$(api_get user)" || die "cannot read the authenticated user"
LOGIN="$(jq -r '.login // empty' <<<"$USER_JSON")"
[[ -n "$LOGIN" ]] || die "not authenticated with gh"
say "authenticated account: ${LOGIN}"
if [[ "$MODE" == "apply" ]]; then require_owner_login "$LOGIN"; fi

REPO_JSON="$(api_get "$R")" || die "cannot read ${FULL_NAME}"
[[ "$(jq -r '.id' <<<"$REPO_JSON")" == "$REPO_ID" ]] || die "repository ID mismatch: refusing to act on anything but ${FULL_NAME} (${REPO_ID})"
[[ "$(jq -r '.full_name' <<<"$REPO_JSON")" == "$FULL_NAME" ]] || die "repository name mismatch"
[[ "$(jq -r '.default_branch' <<<"$REPO_JSON")" == "$DEFAULT_BRANCH" ]] || die "default branch is not ${DEFAULT_BRANCH}"
[[ "$(jq -r '.archived' <<<"$REPO_JSON")" == "false" ]] || die "repository is archived"
IS_ADMIN="$(jq -r '.permissions.admin // false' <<<"$REPO_JSON")"
if [[ "$IS_ADMIN" != "true" ]]; then
  [[ "$MODE" == "dry-run" ]] || die "${LOGIN} is not an administrator of ${FULL_NAME}; ${MODE} needs admin to read ruleset detail"
  say "WARNING: ${LOGIN} is not an administrator; some settings will read as unknown"
fi

if [[ "$MODE" == "apply" ]]; then
  printf 'Type %s to confirm applying settings: ' "$FULL_NAME" >&2
  IFS= read -r ANSWER || die "no confirmation given"
  [[ "$ANSWER" == "$FULL_NAME" ]] || die "confirmation text did not match; nothing changed"
fi

# 2. Visibility and plan ---------------------------------------------------
VISIBILITY="$(jq -r '.visibility' <<<"$REPO_JSON")"
OWNER_TYPE="$(jq -r '.owner.type' <<<"$REPO_JSON")"
PLAN="$(jq -r '.plan.name // "unknown"' <<<"$USER_JSON")"
say "repository: ${FULL_NAME} id=${REPO_ID} visibility=${VISIBILITY} owner_type=${OWNER_TYPE} plan=${PLAN}"
if [[ "$VISIBILITY" != "public" ]]; then
  # Rulesets and secret scanning on private repos are plan-gated. Never assume support.
  if [[ "$OWNER_TYPE" == "User" && "$PLAN" == "free" ]]; then PLAN_GATE=1; else
    if [[ "$OWNER_TYPE" == "User" && "$PLAN" != "unknown" ]]; then PLAN_GATE=0; else PLAN_GATE=2; fi
  fi
  say "NOTE: repository is not public; some settings may be unavailable on this plan"
fi

# 3. Main branch ruleset (P0-1, D-A) --------------------------------------
say "-- P0-1 main ruleset"
rc=0; RULESETS="$(list_rulesets)" || rc=$?
if [[ $rc -ne 0 ]]; then
  if [[ $rc -eq 3 && $PLAN_GATE -ne 0 ]]; then RULESETS="[]"; say "  rulesets not available on this plan"
  else die "cannot list rulesets (read class ${rc}); not guessing"; fi
fi
jq -e 'type=="array"' <<<"$RULESETS" >/dev/null 2>&1 || die "ruleset list is not a JSON array"
MAIN_ID="$(jq -r --arg n "$MAIN_RULESET" '[.[] | select(.name==$n and .target=="branch") | .id][0] // empty' <<<"$RULESETS")"
TAG_ID="$(jq -r --arg n "$TAG_RULESET" '[.[] | select(.name==$n and .target=="tag") | .id][0] // empty' <<<"$RULESETS")"
OTHER="$(jq -r --arg n "$MAIN_RULESET" --arg t "$TAG_RULESET" '[.[] | select(.name!=$n and .name!=$t) | "\(.name)(\(.target),\(.enforcement))"] | join(", ")' <<<"$RULESETS")"
[[ -z "$OTHER" ]] || say "  other rulesets left untouched: ${OTHER}"

# Read BOTH existing rulesets, build BOTH desired states and assert no-weakening on BOTH
# before the first write: a refusal can never leave the run half-applied.
EXISTING_MAIN='{}'
if [[ -n "$MAIN_ID" ]]; then
  require_id "$MAIN_ID"
  EXISTING_MAIN="$(api_get "${R}/rulesets/${MAIN_ID}")" || die "ruleset ${MAIN_ID} exists but its detail cannot be read; not guessing"
  jq -e 'type=="object" and ((.rules|type)=="array")' <<<"$EXISTING_MAIN" >/dev/null 2>&1 || die "ruleset ${MAIN_ID} detail is malformed"
fi
EXISTING_TAG='{}'
if [[ -n "$TAG_ID" ]]; then
  require_id "$TAG_ID"
  EXISTING_TAG="$(api_get "${R}/rulesets/${TAG_ID}")" || die "ruleset ${TAG_ID} exists but its detail cannot be read; not guessing"
  jq -e 'type=="object" and ((.rules|type)=="array")' <<<"$EXISTING_TAG" >/dev/null 2>&1 || die "ruleset ${TAG_ID} detail is malformed"
fi
# Desired: merge with the existing ruleset of the same name. Existing parameters are kept; bypass_actors and exclude are emptied (a tightening).
DESIRED_MAIN="$(build_desired_main "$EXISTING_MAIN")"
DESIRED_TAG="$(build_desired_tag "$EXISTING_TAG")"
if [[ "$MODE" != "verify" ]]; then
  if [[ -n "$MAIN_ID" ]]; then assert_no_weakening "$EXISTING_MAIN" "$DESIRED_MAIN" || die "desired main ruleset would weaken the existing one (${WEAKEN_WHY}); refusing"; fi
  if [[ -n "$TAG_ID" ]]; then assert_no_weakening "$EXISTING_TAG" "$DESIRED_TAG" || die "desired tag ruleset would weaken the existing one (${WEAKEN_WHY}); refusing"; fi
fi

if [[ -n "$MAIN_ID" ]] && main_compliant "$EXISTING_MAIN"; then
  row P0-1 OK "ruleset ${MAIN_RULESET} (id ${MAIN_ID}) active, empty bypass, empty exclude, PR + no force push + no deletion"
elif [[ $PLAN_GATE -ne 0 ]]; then
  plan_gate_row P0-1 "rulesets"
elif [[ "$MODE" == "verify" ]]; then
  row P0-1 MISSING "ruleset ${MAIN_RULESET} absent or not compliant (bypass_actors readable and empty, exclude empty)"; NONCOMPLIANT=1
elif [[ -n "$MAIN_ID" ]]; then
  do_write P0-1 PUT "${R}/rulesets/${MAIN_ID}" "$DESIRED_MAIN" "tighten ruleset ${MAIN_RULESET}"
else
  do_write P0-1 POST "${R}/rulesets" "$DESIRED_MAIN" "create ruleset ${MAIN_RULESET}"
fi

if [[ "$MODE" == "verify" && $PLAN_GATE -eq 0 ]]; then
  rc=0; EFFECTIVE="$(api_get "${R}/rules/branches/${DEFAULT_BRANCH}")" || rc=$?
  if [[ $rc -ne 0 ]]; then row P0-1 UNKNOWN "effective rules on ${DEFAULT_BRANCH} not readable"; NONCOMPLIANT=1
  else
    # Each rule must come from OUR ruleset: rules supplied only by another ruleset do not count.
    for t in deletion non_fast_forward pull_request; do
      if [[ -n "$MAIN_ID" ]] && jq -e --arg t "$t" --arg id "$MAIN_ID" 'any(.[]; .type==$t and ((.ruleset_id|tostring)==$id))' <<<"$EFFECTIVE" >/dev/null 2>&1; then
        row P0-1 OK "effective rule on ${DEFAULT_BRANCH}: ${t} (from ruleset ${MAIN_ID})"
      else row P0-1 MISSING "effective rule missing on ${DEFAULT_BRANCH} from ruleset ${MAIN_ID:-none}: ${t}"; NONCOMPLIANT=1; fi
    done
  fi
fi

# 4. Tag ruleset (P0-2) ----------------------------------------------------
say "-- P0-2 tag ruleset"
if [[ -n "$TAG_ID" ]] && tag_compliant "$EXISTING_TAG"; then
  tag_bypass_row "$EXISTING_TAG" "$TAG_ID"
elif [[ $PLAN_GATE -ne 0 ]]; then
  plan_gate_row P0-2 "rulesets"
elif [[ "$MODE" == "verify" ]]; then
  row P0-2 MISSING "ruleset ${TAG_RULESET} absent or not compliant (exclude empty, bypass RepositoryRole only)"; NONCOMPLIANT=1
elif [[ -n "$TAG_ID" ]]; then
  do_write P0-2 PUT "${R}/rulesets/${TAG_ID}" "$DESIRED_TAG" "tighten ruleset ${TAG_RULESET}"
else
  do_write P0-2 POST "${R}/rulesets" "$DESIRED_TAG" "create ruleset ${TAG_RULESET} with an empty bypass list"
fi

# MANUAL row: --verify reports the EXISTING ruleset; other modes report what the plan leaves.
if [[ "$MODE" == "verify" ]]; then
  if [[ -z "$TAG_ID" || $PLAN_GATE -ne 0 ]]; then
    row P0-2 MANUAL "tag ruleset absent: there is no bypass list to confirm"
    TAG_SRC=""
  else TAG_SRC="$EXISTING_TAG"; fi
else TAG_SRC="$DESIRED_TAG"; fi
if [[ -n "${TAG_SRC:-}" ]]; then
  TAG_BYPASS_N="$(jq -r '(.bypass_actors // []) | length' <<<"$TAG_SRC")"
  if [[ "$TAG_BYPASS_N" == "0" ]]; then
    row P0-2 MANUAL "tag bypass list is EMPTY (strictest). If release tagging needs it, add the 'Repository admin' role in Settings > Rules in the UI and record that in the F01-A02 evidence"
  else
    row P0-2 MANUAL "tag bypass has ${TAG_BYPASS_N} RepositoryRole entr(y/ies), ids: $(jq -r '[(.bypass_actors // [])[].actor_id] | map(tostring) | join(",")' <<<"$TAG_SRC"); confirm in the UI that this is only 'Repository admin' and record it in the F01-A02 evidence"
  fi
fi

# 5. Code security (P0-3): enable only -------------------------------------
say "-- P0-3 code security"
SA="$(jq -c '.security_and_analysis // null' <<<"$REPO_JSON")"
for feat in secret_scanning secret_scanning_push_protection; do
  st="$(jq -r --arg f "$feat" 'if . == null then "unknown" else (.[$f].status // "unknown") end' <<<"$SA")"
  if [[ "$st" == "enabled" ]]; then row P0-3 OK "${feat} enabled"
  elif [[ $PLAN_GATE -ne 0 ]]; then plan_gate_row P0-3 "$feat"
  elif [[ "$MODE" == "verify" ]]; then row P0-3 MISSING "${feat} ${st}"; NONCOMPLIANT=1
  else
    body="$(jq -nc --arg f "$feat" '{security_and_analysis: {($f): {status: "enabled"}}}')"
    do_write P0-3 PATCH "$R" "$body" "enable ${feat} (was ${st})"
  fi
done

rc=0; api_get "${R}/vulnerability-alerts" >/dev/null || rc=$?
case $rc in
  0) row P0-3 OK "Dependabot alerts enabled" ;;
  4) if [[ "$MODE" == "verify" ]]; then row P0-3 MISSING "Dependabot alerts disabled"; NONCOMPLIANT=1
     else do_write P0-3 PUT "${R}/vulnerability-alerts" "" "enable Dependabot alerts"; fi ;;
  *) row P0-3 UNKNOWN "Dependabot alerts status not readable"; NONCOMPLIANT=1 ;;
esac

rc=0; PVR_JSON="$(api_get "${R}/private-vulnerability-reporting")" || rc=$?
if [[ $rc -ne 0 ]]; then row P0-3 UNKNOWN "private vulnerability reporting not readable"; NONCOMPLIANT=1
elif [[ "$(jq -r '.enabled // false' <<<"$PVR_JSON" 2>/dev/null || echo false)" == "true" ]]; then row P0-3 OK "private vulnerability reporting enabled"
elif [[ "$MODE" == "verify" ]]; then row P0-3 MISSING "private vulnerability reporting disabled"; NONCOMPLIANT=1
else do_write P0-3 PUT "${R}/private-vulnerability-reporting" "" "enable private vulnerability reporting"
fi

# 6. Repository merge options: auto-merge off --------------------------------
if [[ "$(jq -r '.allow_auto_merge' <<<"$REPO_JSON")" == "false" ]]; then row REPO OK "auto-merge disabled"
elif [[ "$MODE" == "verify" ]]; then row REPO MISSING "auto-merge enabled"; NONCOMPLIANT=1
else do_write REPO PATCH "$R" "$(jq -nc '{allow_auto_merge: false}')" "disable auto-merge"
fi

# 7. Actions policy (P0-4) -------------------------------------------------
say "-- P0-4 actions policy"
rc=0; AP="$(api_get "${R}/actions/permissions")" || rc=$?
if [[ $rc -ne 0 ]]; then
  row P0-4 UNKNOWN "actions permissions not readable"; NONCOMPLIANT=1
else
  enabled="$(jq -r '.enabled' <<<"$AP")"; allowed="$(jq -r '.allowed_actions // "unknown"' <<<"$AP")"
  pin="$(jq -r 'if has("sha_pinning_required") then (.sha_pinning_required|tostring) else "unsupported" end' <<<"$AP")"
  if [[ "$enabled" != "true" ]]; then
    row P0-4 MANUAL "Actions are disabled (stricter). A02 CI needs them; enabling is an owner decision, not changed here"
  else
    need_put=0; put_ok=1; target="$allowed"
    case "$allowed" in
      local_only) row P0-4 OK "allowed actions: local_only (stricter than required; A02 CI needs GitHub-owned actions: owner decision)" ;;
      selected)
        rc=0; SEL="$(api_get "${R}/actions/permissions/selected-actions")" || rc=$?
        if [[ $rc -ne 0 ]]; then row P0-4 UNKNOWN "selected-actions list not readable"; NONCOMPLIANT=1
        elif jq -e '.github_owned_allowed==true and .verified_allowed==false and ((.patterns_allowed // []) | length)==0' <<<"$SEL" >/dev/null 2>&1; then
          row P0-4 OK "allowed actions: selected, GitHub-owned only"
        else
          row P0-4 REVIEW "selected list is not GitHub-owned-only (github_owned=$(jq -r '.github_owned_allowed' <<<"$SEL"), verified=$(jq -r '.verified_allowed' <<<"$SEL"), patterns=$(jq -r '(.patterns_allowed // []) | length' <<<"$SEL")); NOT changed, owner to review"
          NONCOMPLIANT=1
        fi ;;
      all)
        if [[ "$MODE" == "verify" ]]; then row P0-4 MISSING "allowed actions: all"; NONCOMPLIANT=1
        else need_put=1; target="selected"; fi ;;
      *) row P0-4 UNKNOWN "allowed actions value unrecognised (${allowed}); no write attempted"; NONCOMPLIANT=1; put_ok=0 ;;
    esac
    withpin=0
    if [[ "$pin" == "true" ]]; then row P0-4 OK "full-SHA pinning required"; withpin=1
    elif [[ "$pin" == "unsupported" ]]; then row P0-4 UNSUPPORTED "SHA-pinning policy not offered by the API for this repository; enforced by review instead"; UNSUPPORTED=1
    elif [[ "$MODE" == "verify" || $put_ok -eq 0 ]]; then row P0-4 MISSING "full-SHA pinning not required"; NONCOMPLIANT=1
    else withpin=1; need_put=1; fi
    if [[ $need_put -eq 1 && $put_ok -eq 1 && "$MODE" != "verify" ]]; then
      body="$(jq -nc --arg a "$target" --argjson p "$withpin" '{enabled: true, allowed_actions: $a} + (if $p == 1 then {sha_pinning_required: true} else {} end)')"
      do_write P0-4 PUT "${R}/actions/permissions" "$body" "actions policy: allowed_actions=${target}, sha pinning kept/required"
      PERM_RESULT="$WRITE_RESULT"   # the read-back depends on THIS write, not on the selected-actions write
      if [[ "$allowed" == "all" && ( "$WRITE_RESULT" == "OK" || "$WRITE_RESULT" == "DRY" ) ]]; then
        do_write P0-4 PUT "${R}/actions/permissions/selected-actions" \
          "$(jq -nc '{github_owned_allowed: true, verified_allowed: false, patterns_allowed: []}')" "selected list: GitHub-owned only"
      fi
      if [[ "$MODE" == "apply" && "$PERM_RESULT" == "OK" && $withpin -eq 1 ]]; then
        readback_pinning
      fi
    fi
  fi
fi

rc=0; WF="$(api_get "${R}/actions/permissions/workflow")" || rc=$?
if [[ $rc -ne 0 ]]; then row P0-4 UNKNOWN "workflow token permissions not readable"; NONCOMPLIANT=1
elif [[ "$(jq -r '.default_workflow_permissions' <<<"$WF")" == "read" && "$(jq -r '.can_approve_pull_request_reviews' <<<"$WF")" == "false" ]]; then
  row P0-4 OK "GITHUB_TOKEN default read; Actions cannot approve PRs"
elif [[ "$MODE" == "verify" ]]; then row P0-4 MISSING "workflow token permissions too broad"; NONCOMPLIANT=1
else do_write P0-4 PUT "${R}/actions/permissions/workflow" \
       "$(jq -nc '{default_workflow_permissions: "read", can_approve_pull_request_reviews: false}')" "GITHUB_TOKEN default read; Actions cannot approve PRs"
fi

rc=0; FORK="$(api_get "${R}/actions/permissions/fork-pr-contributor-approval")" || rc=$?
if [[ $rc -eq 4 ]]; then row P0-4 UNSUPPORTED "fork PR approval policy not offered by the API here; set it on the Actions settings page"; UNSUPPORTED=1
elif [[ $rc -ne 0 ]]; then row P0-4 UNKNOWN "fork PR approval policy not readable"; NONCOMPLIANT=1
elif [[ "$(jq -r '.approval_policy' <<<"$FORK")" == "all_external_contributors" ]]; then row P0-4 OK "fork PR workflows need approval for all external contributors"
elif [[ "$MODE" == "verify" ]]; then row P0-4 MISSING "fork PR approval policy $(jq -r '.approval_policy' <<<"$FORK")"; NONCOMPLIANT=1
else do_write P0-4 PUT "${R}/actions/permissions/fork-pr-contributor-approval" \
       "$(jq -nc '{approval_policy: "all_external_contributors"}')" "fork PR approval: all external contributors"
fi

# 8. Read-only inventory (counts only, never values) ------------------------
say "-- inventory (read-only)"
for ep in actions/variables environments; do
  rc=0; INV="$(api_get "${R}/${ep}")" || rc=$?
  if [[ $rc -eq 0 ]]; then n="$(jq -r '.total_count // "?"' <<<"$INV" 2>/dev/null || echo '?')"; else n="not readable"; fi
  row INV INFO "${ep}: ${n}"
done
row INV INFO "merge methods: merge=$(jq -r .allow_merge_commit <<<"$REPO_JSON") squash=$(jq -r .allow_squash_merge <<<"$REPO_JSON") rebase=$(jq -r .allow_rebase_merge <<<"$REPO_JSON") (unchanged)"
rc=0; api_get "${R}/branches/${DEFAULT_BRANCH}/protection" >/dev/null || rc=$?
case $rc in
  0) row INV INFO "classic branch protection on ${DEFAULT_BRANCH}: present (read-only, never modified)" ;;
  4) row INV INFO "classic branch protection on ${DEFAULT_BRANCH}: none (HTTP 404; read-only)" ;;
  *) row INV INFO "classic branch protection on ${DEFAULT_BRANCH}: not readable (read-only)" ;;
esac

# 9. CODEOWNERS (P0-5) and code-owner review (P0-6): not changed by this script
say "-- P0-5 / P0-6"
P05_WHY=(); P05_MANUAL=0
rc=0; BRJ="$(api_get "${R}/branches/${DEFAULT_BRANCH}")" || rc=$?
MAIN_SHA=""
if [[ $rc -ne 0 ]]; then P05_WHY+=("default branch not readable (read class ${rc})")
else
  MAIN_SHA="$(jq -s -er 'if length==1 and (.[0]|type)=="object" and (.[0].commit|type)=="object"
      and (.[0].commit.sha|type)=="string" and (.[0].commit.sha|test("\\A[0-9a-f]{40}\\z")) then .[0].commit.sha else empty end' <<<"$BRJ" 2>/dev/null)" ||
    { MAIN_SHA=""; P05_WHY+=("default branch did not resolve to one 40-hex commit SHA"); }
fi
if [[ -n "$MAIN_SHA" ]]; then
  rc=0; TREEJ="$(api_get "${R}/git/trees/${MAIN_SHA}?recursive=1")" || rc=$?
  if [[ $rc -ne 0 ]]; then P05_WHY+=("git tree not readable (read class ${rc})")
  elif ! jq -s -e 'length==1 and (.[0]|type)=="object" and .[0].truncated==false and (.[0].tree|type)=="array"' <<<"$TREEJ" >/dev/null 2>&1; then
    P05_WHY+=("git tree is malformed or truncated")
  else
    TREEJ="$(jq -c -s '.[0]' <<<"$TREEJ")"
    CO_SHA=""; PROP_SHA=""
    rc=0; CO_SHA="$(tree_entry "$TREEJ" ".github/CODEOWNERS")" || rc=$?
    if [[ $rc -eq 1 ]]; then P05_MANUAL=1; CO_SHA=""
    elif [[ $rc -ne 0 ]]; then CO_SHA=""; P05_WHY+=(".github/CODEOWNERS is not exactly one regular file (blob, 100644) with a 40-hex SHA"); fi
    if [[ $P05_MANUAL -eq 0 ]]; then
      rc=0; PROP_SHA="$(tree_entry "$TREEJ" "docs/governance/CODEOWNERS.proposed")" || rc=$?
      if [[ $rc -ne 0 ]]; then PROP_SHA=""; P05_WHY+=("proposal is not exactly one regular file (blob, 100644) with a 40-hex SHA"); fi
      if [[ -n "$CO_SHA" && -n "$PROP_SHA" && "$CO_SHA" != "$PROP_SHA" ]]; then P05_WHY+=("CODEOWNERS differs from the proposal"); fi
      if [[ -n "$CO_SHA" && "$CO_SHA" != "$EXPECTED_CODEOWNERS_BLOB" ]]; then P05_WHY+=("CODEOWNERS is not the pinned baseline"); fi
      if [[ -n "$PROP_SHA" && "$PROP_SHA" != "$EXPECTED_CODEOWNERS_BLOB" ]]; then P05_WHY+=("proposal is not the pinned baseline"); fi
      rc=0; ERRJ="$(api_get "${R}/codeowners/errors?ref=${MAIN_SHA}")" || rc=$?
      if [[ $rc -ne 0 ]]; then P05_WHY+=("syntax check not readable (read class ${rc})")
      elif ! jq -s -e 'length==1 and (.[0]|type)=="object" and (.[0]|has("errors")) and (.[0].errors|type)=="array" and (.[0].errors|length)==0' <<<"$ERRJ" >/dev/null 2>&1; then
        P05_WHY+=("syntax check did not return exactly one object with an empty errors array")
      fi
    fi
  fi
fi
if [[ $P05_MANUAL -eq 1 ]]; then
  row P0-5 MANUAL "no .github/CODEOWNERS on ${DEFAULT_BRANCH} at ${MAIN_SHA:0:12}: copy docs/governance/CODEOWNERS.proposed in a human-authored PR"
  NONCOMPLIANT=1
elif [[ ${#P05_WHY[@]} -eq 0 ]]; then
  row P0-5 OK ".github/CODEOWNERS and the proposal both match the pinned baseline at ${MAIN_SHA:0:12}; syntax errors: 0"
else
  P05_JOINED="$(IFS=';'; printf '%s' "${P05_WHY[*]}")"
  row P0-5 REVIEW ".github/CODEOWNERS on ${DEFAULT_BRANCH}: ${P05_JOINED}; human review needed"; NONCOMPLIANT=1
fi
row P0-6 DEFERRED "Require review from Code Owners stays OFF while §2a applies (D-A); not changed"

readiness_rows

# Report --------------------------------------------------------------------
print_report
cat <<'EOF'

Manual steps (human only; this script never pushes):
  P0-5  Open a PR that copies docs/governance/CODEOWNERS.proposed to .github/CODEOWNERS,
        authored and merged by the administrator. Any later change to the proposal updates
        .github/CODEOWNERS and EXPECTED_CODEOWNERS_BLOB in the same reviewed PR.
        Record the merge SHA.
  P0-8  GATE (c): from a scratch clone, try to push a throwaway commit straight to main:
          git switch -c p0-8-probe origin/main
          git commit --allow-empty -m "P0-8 probe: must be refused"
          git push origin HEAD:main        # expected: refused by ruleset
        Record the refusal (redacted). If the push is ACCEPTED, stop: protection is not
        active. Revert it through a PR and re-run this script. Delete only the local
        p0-8-probe branch afterwards.
  P0-7  Interim single-maintainer model (§2a): 0 required approvals is intentional.
EOF

case "$MODE" in
  apply)
    say ""
    say "-- complete re-check in --verify mode on fresh reads"
    vrc=0; "$BASH" "$SELF" --verify ${TAG_ADMIN_ROLE_ID:+--tag-admin-role-id "$TAG_ADMIN_ROLE_ID"} || vrc=$?
    exit "$vrc" ;;
  verify)
    if [[ $NONCOMPLIANT -ne 0 ]]; then print_summary "NON-COMPLIANT"; exit 2; fi
    if [[ $UNSUPPORTED -ne 0 ]]; then
      say "Exit 3 is NOT a PASS: some settings are UNSUPPORTED on this account or plan."
      say "Each UNSUPPORTED row needs UI evidence (settings page record) before it can be accepted."
      print_summary "COMPLIANT EXCEPT UNSUPPORTED ROWS (NOT A PASS)"
      exit 3
    fi
    print_summary "COMPLIANT"
    exit 0 ;;
  *)
    if [[ $UNSUPPORTED -ne 0 ]]; then say "Some settings are UNSUPPORTED: a later --verify exits 3, which is NOT a PASS; each such row needs UI evidence."; fi
    print_summary "NOT EVALUATED (dry run)"
    exit 0 ;;
esac
