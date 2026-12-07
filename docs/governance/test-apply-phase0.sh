#!/usr/bin/env bash
# Offline test harness for apply-phase0.sh. No network: `gh` is a stub on PATH that serves
# canned JSON from a temp fixture directory and REFUSES every write (-X, --input, -f, -F).
# Usage: bash docs/governance/test-apply-phase0.sh
set -uo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SCRIPT="$HERE/apply-phase0.sh"
W="$(mktemp -d)"
cleanup() { [[ -n "${W:-}" && -d "$W" ]] && rm -rf "${W:?}"; }
trap cleanup EXIT
STUB="$W/bin"; mkdir -p "$STUB"
PASS=0; FAIL=0
P="repos/gypsy5oul/Aegis"

cat >"$STUB/gh" <<'STUB_EOF'
#!/usr/bin/env bash
# Stub gh. FIX = fixture dir. Key = path without query, "/" -> "__". A .err file wins over .json.
[[ "${1:-}" == "api" ]] || { echo "stub: only 'gh api' supported" >&2; exit 98; }
shift
path=""
while [[ $# -gt 0 ]]; do
  case "$1" in
    -H) shift 2; continue ;;
    -X|--method|--input|-f|-F|--field|--raw-field)
      echo "WRITE-ATTEMPT $*" >>"$FIX/calls.log"; echo "stub: writes are refused" >&2; exit 99 ;;
    -*) shift; continue ;;
    *) path="$1"; shift ;;
  esac
done
echo "GET $path" >>"$FIX/calls.log"
key="${path%%\?*}"; key="${key//\//__}"
if [[ -f "$FIX/$key.err" ]]; then cat "$FIX/$key.err" >&2; exit 1; fi
if [[ -f "$FIX/$key.json" ]]; then cat "$FIX/$key.json"; exit 0; fi
echo "gh: Not Found (HTTP 404)" >&2; exit 1
STUB_EOF
chmod +x "$STUB/gh"

put() { printf '%s' "$2" >"$FIX/${1//\//__}.json"; }   # put PATH JSON
fail_with() { printf '%s\n' "$2" >"$FIX/${1//\//__}.err"; }

new_fixture() {
  FIX="$(mktemp -d -p "$W")"; : >"$FIX/calls.log"
  put user '{"login":"gypsy5oul","plan":{"name":"free"}}'
  put "$P" '{"id":1484552480,"full_name":"gypsy5oul/Aegis","default_branch":"main","archived":false,
    "permissions":{"admin":true},"visibility":"public","owner":{"type":"User"},"allow_auto_merge":false,
    "allow_merge_commit":true,"allow_squash_merge":true,"allow_rebase_merge":false,
    "security_and_analysis":{"secret_scanning":{"status":"enabled"},"secret_scanning_push_protection":{"status":"enabled"}}}'
  put "$P/rulesets" '[{"id":11,"name":"aegis-main-phase0","target":"branch","enforcement":"active"},
                      {"id":12,"name":"aegis-tags-v-phase0","target":"tag","enforcement":"active"}]'
  put "$P/rulesets/11" '{"id":11,"name":"aegis-main-phase0","target":"branch","enforcement":"active","bypass_actors":[],
    "conditions":{"ref_name":{"include":["~DEFAULT_BRANCH"],"exclude":[]}},
    "rules":[{"type":"deletion"},{"type":"non_fast_forward"},
      {"type":"pull_request","parameters":{"required_approving_review_count":0,"dismiss_stale_reviews_on_push":true,
        "require_code_owner_review":false,"require_last_push_approval":false,"required_review_thread_resolution":true}}]}'
  put "$P/rulesets/12" '{"id":12,"name":"aegis-tags-v-phase0","target":"tag","enforcement":"active",
    "bypass_actors":[{"actor_id":5,"actor_type":"RepositoryRole","bypass_mode":"always"}],
    "conditions":{"ref_name":{"include":["refs/tags/v*"],"exclude":[]}},
    "rules":[{"type":"creation"},{"type":"update"},{"type":"deletion"},{"type":"non_fast_forward"}]}'
  put "$P/rules/branches/main" '[{"type":"deletion"},{"type":"non_fast_forward"},{"type":"pull_request"}]'
  put "$P/vulnerability-alerts" ''
  put "$P/private-vulnerability-reporting" '{"enabled":true}'
  put "$P/actions/permissions" '{"enabled":true,"allowed_actions":"selected","sha_pinning_required":true}'
  put "$P/actions/permissions/selected-actions" '{"github_owned_allowed":true,"verified_allowed":false,"patterns_allowed":[]}'
  put "$P/actions/permissions/workflow" '{"default_workflow_permissions":"read","can_approve_pull_request_reviews":false}'
  put "$P/actions/permissions/fork-pr-contributor-approval" '{"approval_policy":"all_external_contributors"}'
  for e in actions/secrets actions/variables actions/runners environments; do put "$P/$e" '{"total_count":0}'; done
  put "$P/contents/.github/CODEOWNERS" '{"sha":"abc"}'
  put "$P/contents/docs/governance/CODEOWNERS.proposed" '{"sha":"abc"}'
  put "$P/codeowners/errors" '{"errors":[]}'
}

# run [ENV=VAL ...] -- args : isolated env, stdin from /dev/null (not a tty)
run() {
  local envs=(); while [[ "$1" != "--" ]]; do envs+=("$1"); shift; done; shift
  OUT="$W/out"; ERR="$W/err"
  env -i PATH="$STUB:/usr/bin:/bin" HOME="$W" FIX="$FIX" "${envs[@]}" bash "$SCRIPT" "$@" >"$OUT" 2>"$ERR" </dev/null
  RC=$?
}

ok()   { PASS=$((PASS+1)); printf '  PASS %s\n' "$1"; }
bad()  { FAIL=$((FAIL+1)); printf '  FAIL %s\n' "$1"; }
check() { if [[ "$2" == "$3" ]]; then ok "$1"; else bad "$1 (got '$2', want '$3')"; fi; }
has()   { if grep -Eq -- "$2" "$OUT" "$ERR" 2>/dev/null; then ok "$1"; else bad "$1 (missing /$2/)"; fi; }
hasnt() { if grep -Eq -- "$2" "$OUT" 2>/dev/null; then bad "$1 (found /$2/)"; else ok "$1"; fi; }
nowrite() { if grep -q WRITE-ATTEMPT "$FIX/calls.log"; then bad "$1 (stub saw a -X/--input call)"; else ok "$1"; fi; }
body_of() { sed -n "s#^  WOULD $1 /$2 ##p" "$OUT" | head -n1; }   # METHOD PATH
jqt() { if jq -e "$2" <<<"$3" >/dev/null 2>&1; then ok "$1"; else bad "$1 (jq: $2)"; fi; }

echo "(a) ruleset detail GET returns HTTP 500"
new_fixture; fail_with "$P/rulesets/11" "gh: Server Error (HTTP 500)"
run -- ; check "exit 1" "$RC" 1; hasnt "no WOULD" 'WOULD'; hasnt "no APPLIED" 'APPLIED'; has "ABORT message" 'cannot be read'
new_fixture; fail_with "$P/rulesets/12" "gh: Server Error (HTTP 500)"
run -- ; check "tag detail 500: exit 1" "$RC" 1; hasnt "no WOULD" 'WOULD'

echo "(b) existing main ruleset with required_reviewers, count 2, code owner, status checks, Integration bypass"
new_fixture
put "$P/rulesets/11" '{"id":11,"name":"aegis-main-phase0","target":"branch","enforcement":"active",
  "bypass_actors":[{"actor_id":99,"actor_type":"Integration","bypass_mode":"always"}],
  "conditions":{"ref_name":{"include":["~DEFAULT_BRANCH","refs/heads/release/*"],"exclude":[]}},
  "rules":[{"type":"required_status_checks","parameters":{"required_status_checks":[{"context":"ci"}],"strict_required_status_checks_policy":true}},
    {"type":"pull_request","parameters":{"required_approving_review_count":2,"dismiss_stale_reviews_on_push":false,
      "require_code_owner_review":true,"require_last_push_approval":true,"required_review_thread_resolution":false,
      "required_reviewers":[{"reviewer":{"id":7,"type":"Team"},"file_patterns":["*"],"minimum_approvals":1}]}}]}'
run -- ; check "exit 0 (dry run)" "$RC" 0
B="$(body_of PUT "$P/rulesets/11")"
jqt "PUT present" '.name=="aegis-main-phase0"' "$B"
jqt "keeps required_reviewers" '[.rules[]|select(.type=="pull_request")|.parameters.required_reviewers[0].reviewer.id]==[7]' "$B"
jqt "keeps count 2" '[.rules[]|select(.type=="pull_request")|.parameters.required_approving_review_count]==[2]' "$B"
jqt "keeps code-owner review true" '[.rules[]|select(.type=="pull_request")|.parameters.require_code_owner_review]==[true]' "$B"
jqt "keeps last push approval true" '[.rules[]|select(.type=="pull_request")|.parameters.require_last_push_approval]==[true]' "$B"
jqt "keeps status checks" '[.rules[]|select(.type=="required_status_checks")|.parameters.required_status_checks[0].context]==["ci"]' "$B"
jqt "drops bypass" '.bypass_actors==[]' "$B"
jqt "keeps include patterns" '(.conditions.ref_name.include|index("refs/heads/release/*")!=null)' "$B"
nowrite "no write call"

echo "(c) tag ruleset exists, bypass_actors missing from response"
new_fixture
put "$P/rulesets/12" '{"id":12,"name":"aegis-tags-v-phase0","target":"tag","enforcement":"active",
  "conditions":{"ref_name":{"include":["refs/tags/v*"],"exclude":[]}},
  "rules":[{"type":"creation"},{"type":"update"},{"type":"deletion"},{"type":"non_fast_forward"}]}'
run -- ; check "exit 0" "$RC" 0
B="$(body_of PUT "$P/rulesets/12")"
jqt "PUT bypass is []" '.bypass_actors==[]' "$B"
run -- --verify; check "verify: exit 2 (has bypass_actors required)" "$RC" 2

echo "(d) rulesets list fails"
new_fixture; fail_with "$P/rulesets" "gh: Server Error (HTTP 500)"
run -- ; check "exit 1" "$RC" 1; hasnt "no WOULD" 'WOULD'
new_fixture; fail_with "$P/rulesets" "gh: Forbidden (HTTP 403)"
run -- ; check "403 on public repo: exit 1" "$RC" 1

echo "(e) exclude contains ~DEFAULT_BRANCH"
new_fixture
put "$P/rulesets/11" '{"id":11,"name":"aegis-main-phase0","target":"branch","enforcement":"active","bypass_actors":[],
  "conditions":{"ref_name":{"include":["~DEFAULT_BRANCH"],"exclude":["~DEFAULT_BRANCH","refs/heads/main","refs/heads/wip/*"]}},
  "rules":[{"type":"deletion"},{"type":"non_fast_forward"},
   {"type":"pull_request","parameters":{"required_approving_review_count":0,"dismiss_stale_reviews_on_push":true,
    "require_code_owner_review":false,"require_last_push_approval":false,"required_review_thread_resolution":true}}]}'
run -- --verify; check "verify: exit 2" "$RC" 2; has "MISSING row" 'P0-1 +MISSING'
run -- ; B="$(body_of PUT "$P/rulesets/11")"
jqt "desired exclude drops ~DEFAULT_BRANCH and refs/heads/main, keeps others" '.conditions.ref_name.exclude==["refs/heads/wip/*"]' "$B"
new_fixture
put "$P/rulesets/12" '{"id":12,"name":"aegis-tags-v-phase0","target":"tag","enforcement":"active","bypass_actors":[],
  "conditions":{"ref_name":{"include":["refs/tags/v*"],"exclude":["refs/tags/v*"]}},
  "rules":[{"type":"creation"},{"type":"update"},{"type":"deletion"},{"type":"non_fast_forward"}]}'
run -- --verify; check "tag exclude refs/tags/v*: verify exit 2" "$RC" 2

echo "(f) selected-actions list has patterns_allowed [\"*\"]"
new_fixture; put "$P/actions/permissions/selected-actions" '{"github_owned_allowed":true,"verified_allowed":false,"patterns_allowed":["*"]}'
run -- ; check "dry-run exit 0" "$RC" 0; has "REVIEW row" 'P0-4 +REVIEW'; hasnt "no PUT selected-actions" 'WOULD PUT .*selected-actions'
run -- --verify; check "verify exit 2" "$RC" 2; hasnt "no PUT in verify" 'WOULD'
new_fixture; put "$P/actions/permissions/selected-actions" '{"github_owned_allowed":true,"verified_allowed":true,"patterns_allowed":[]}'
run -- ; has "verified_allowed true: REVIEW" 'P0-4 +REVIEW'; hasnt "no PUT selected-actions" 'WOULD PUT .*selected-actions'

echo "(g) --verify exit codes"
new_fixture; run -- --verify; check "all compliant: exit 0" "$RC" 0; hasnt "no WOULD" 'WOULD'
new_fixture; put "$P/actions/permissions" '{"enabled":true,"allowed_actions":"selected"}'
run -- --verify; check "one UNSUPPORTED row: exit 3" "$RC" 3; has "UNSUPPORTED row" 'P0-4 +UNSUPPORTED'
new_fixture; put "$P/actions/permissions" '{"enabled":true,"allowed_actions":"selected"}'; put "$P/private-vulnerability-reporting" '{"enabled":false}'
run -- --verify; check "UNSUPPORTED plus non-compliant: exit 2" "$RC" 2
new_fixture; put "$P" "$(jq '.permissions.admin=false' "$FIX/${P//\//__}.json")"
run -- --verify; check "verify needs admin: exit 1" "$RC" 1

echo "(h) --apply refused before any write"
new_fixture; run CLAUDECODE=1 -- --apply; check "CLAUDECODE: exit 1" "$RC" 1; has "names CLAUDECODE" 'CLAUDECODE is set'; nowrite "no write"; hasnt "no APPLIED" 'APPLIED'
new_fixture; run CI=true -- --apply; check "CI: exit 1" "$RC" 1; has "names CI" 'CI is set'; nowrite "no write"
new_fixture; run GITHUB_ACTIONS=true -- --apply; check "GITHUB_ACTIONS: exit 1" "$RC" 1; nowrite "no write"
new_fixture; run -- --apply; check "no tty: exit 1" "$RC" 1; has "interactive terminal" 'interactive terminal'; nowrite "no write"
check "no GET before refusal" "$(wc -l <"$FIX/calls.log" | tr -d ' ')" 0

echo "(i) dry run never applies and the stub sees no -X call"
new_fixture; fail_with "$P/vulnerability-alerts" "gh: Not Found (HTTP 404)"
put "$P/actions/permissions" '{"enabled":true,"allowed_actions":"all","sha_pinning_required":false}'
put "$P/rulesets/11" '{"id":11,"name":"aegis-main-phase0","target":"branch","enforcement":"active","bypass_actors":[{"actor_id":1,"actor_type":"Integration","bypass_mode":"always"}],
  "conditions":{"ref_name":{"include":["~DEFAULT_BRANCH"],"exclude":[]}},"rules":[{"type":"deletion"}]}'
run --
check "exit 0" "$RC" 0; has "WOULD lines exist" 'WOULD (PUT|PATCH|POST)'; hasnt "no APPLIED" 'APPLIED'; nowrite "no -X call"
B="$(body_of PUT "$P/actions/permissions")"
jqt "one actions PUT carries enabled, allowed_actions=selected, pinning true" '.enabled==true and .allowed_actions=="selected" and .sha_pinning_required==true' "$B"
hasnt "never allowed_actions none" '"none"'

echo "(j) write classification (function-level; gh shadowed by a shell function, no network)"
cls() { ( source "$SCRIPT"; classify_write "$1" ); }
check "422 unavailable -> UNSUPPORTED" "$(cls 'gh: Validation Failed: feature not available for this plan (HTTP 422)')" UNSUPPORTED
check "404 unavailable -> UNSUPPORTED" "$(cls 'gh: Not Found: this setting is unavailable (HTTP 404)')" UNSUPPORTED
check "422 plain validation -> FAILED" "$(cls 'gh: Validation Failed (HTTP 422)')" FAILED
check "500 'not available' -> FAILED" "$(cls 'gh: not available (HTTP 500)')" FAILED
check "403 -> FAILED" "$(cls 'gh: Forbidden (HTTP 403)')" FAILED
r="$( ( source "$SCRIPT"; MODE=apply; ERRF="$(mktemp)"
   gh() { echo 'gh: Server Error (HTTP 500)' >&2; return 1; }
   do_write T PUT x '{}' d >/dev/null; printf '%s | NC=%s\n' "${REPORT[0]}" "$NONCOMPLIANT"; rm -f "$ERRF" ) )"
if grep -q 'FAILED' <<<"$r" && grep -q 'NC=1' <<<"$r" && ! grep -q 'CHANGE' <<<"$r"; then ok "failed write -> FAILED row, NONCOMPLIANT, no CHANGE"; else bad "failed write row: $r"; fi
r="$( ( source "$SCRIPT"; MODE=apply; ERRF="$(mktemp)"
   gh() { echo 'gh: Validation Failed: not available on this plan (HTTP 422)' >&2; return 1; }
   do_write T PUT x '{}' d >/dev/null; printf '%s | NC=%s UN=%s\n' "${REPORT[0]}" "$NONCOMPLIANT" "$UNSUPPORTED"; rm -f "$ERRF" ) )"
if grep -q 'UNSUPPORTED' <<<"$r" && grep -q 'UN=1' <<<"$r" && grep -q 'NC=0' <<<"$r"; then ok "422 unavailable write -> UNSUPPORTED row"; else bad "unsupported write row: $r"; fi

echo "(k) no-weakening assertion"
aw() { ( source "$SCRIPT"; if assert_no_weakening "$1" "$2"; then echo ok; else echo refused; fi ); }
E='{"bypass_actors":[],"conditions":{"ref_name":{"include":["a"]}},"rules":[{"type":"deletion"},{"type":"pull_request","parameters":{"required_approving_review_count":2,"require_code_owner_review":true}}]}'
check "identical ok" "$(aw "$E" "$E")" ok
check "lower count refused" "$(aw "$E" "${E/\"required_approving_review_count\":2/\"required_approving_review_count\":1}")" refused
check "true->false refused" "$(aw "$E" "${E/\"require_code_owner_review\":true/\"require_code_owner_review\":false}")" refused
check "rule dropped refused" "$(aw "$E" '{"bypass_actors":[],"conditions":{"ref_name":{"include":["a"]}},"rules":[{"type":"pull_request","parameters":{"required_approving_review_count":2,"require_code_owner_review":true}}]}')" refused
check "include dropped refused" "$(aw "$E" '{"bypass_actors":[],"conditions":{"ref_name":{"include":["b"]}},"rules":[{"type":"deletion"},{"type":"pull_request","parameters":{"required_approving_review_count":2,"require_code_owner_review":true}}]}')" refused
check "new bypass refused" "$(aw "$E" "${E/\"bypass_actors\":[]/\"bypass_actors\":[{\"actor_id\":1,\"actor_type\":\"Integration\"}]}")" refused

echo
echo "passed=$PASS failed=$FAIL"
[[ $FAIL -eq 0 ]]
