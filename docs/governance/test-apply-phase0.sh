#!/usr/bin/env bash
# Offline test harness for apply-phase0.sh. No network: `gh` is a stub on PATH that serves
# canned JSON from a temp fixture directory and REFUSES every write (-X, --input, -f, -F).
# Usage: bash docs/governance/test-apply-phase0.sh
set -uo pipefail
# A sourced function-level test must never reach a real gh or a real credential.
unset GH_TOKEN GITHUB_TOKEN GH_ENTERPRISE_TOKEN GH_DEBUG DEBUG GH_REPO

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SCRIPT="$HERE/apply-phase0.sh"
W="$(mktemp -d)"
cleanup() { [[ -n "${W:-}" && -d "$W" ]] && rm -rf "${W:?}"; }
trap cleanup EXIT
STUB="$W/bin"; mkdir -p "$STUB"
PASS=0; FAIL=0
P="repos/gypsy5oul/Aegis"
SHA_A="$(printf 'a%.0s' $(seq 1 40))"; SHA_B="$(printf 'b%.0s' $(seq 1 40))"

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
# A real gh would log requests (and could expose the token) under these variables.
if [[ -n "${GH_DEBUG:-}${DEBUG:-}" ]]; then echo "DEBUG-LEAK token=${GH_TOKEN:-}" >&2; echo "DEBUG-ENV-SEEN" >>"$FIX/calls.log"; fi
key="${path%%\?*}"; key="${key//\//__}"
re='[?&]page=([0-9]+)'
if [[ "$path" =~ $re && "${BASH_REMATCH[1]}" -gt 1 ]]; then
  pf="$FIX/$key.p${BASH_REMATCH[1]}.json"
  if [[ -f "$pf" ]]; then cat "$pf"; else echo '[]'; fi
  exit 0
fi
if [[ -f "$FIX/$key.err" ]]; then cat "$FIX/$key.err" >&2; exit 1; fi
if [[ -f "$FIX/$key.json" ]]; then cat "$FIX/$key.json"; exit 0; fi
echo "gh: Not Found (HTTP 404)" >&2; exit 1
STUB_EOF
chmod +x "$STUB/gh"
export PATH="$STUB:$PATH"

put() { printf '%s' "$2" >"$FIX/${1//\//__}.json"; }   # put PATH JSON
fail_with() { printf '%s\n' "$2" >"$FIX/${1//\//__}.err"; }

T_BASE='{"id":12,"name":"aegis-tags-v-phase0","target":"tag","enforcement":"active","bypass_actors":[],
    "conditions":{"ref_name":{"include":["refs/tags/v*"],"exclude":[]}},
    "rules":[{"type":"creation"},{"type":"update"},{"type":"deletion"},{"type":"non_fast_forward"}]}'
M_BASE='{"id":11,"name":"aegis-main-phase0","target":"branch","enforcement":"active","bypass_actors":[],
    "conditions":{"ref_name":{"include":["~DEFAULT_BRANCH"],"exclude":[]}},
    "rules":[{"type":"deletion"},{"type":"non_fast_forward"},
      {"type":"pull_request","parameters":{"required_approving_review_count":0,"dismiss_stale_reviews_on_push":true,
        "require_code_owner_review":false,"require_last_push_approval":false,"required_review_thread_resolution":true}}]}'

new_fixture() {
  FIX="$(mktemp -d -p "$W")"; : >"$FIX/calls.log"
  put user '{"login":"gypsy5oul","plan":{"name":"free"}}'
  put "$P" '{"id":1484552480,"full_name":"gypsy5oul/Aegis","default_branch":"main","archived":false,
    "permissions":{"admin":true},"visibility":"public","owner":{"type":"User"},"allow_auto_merge":false,
    "allow_merge_commit":true,"allow_squash_merge":true,"allow_rebase_merge":false,
    "security_and_analysis":{"secret_scanning":{"status":"enabled"},"secret_scanning_push_protection":{"status":"enabled"}}}'
  put "$P/rulesets" '[{"id":11,"name":"aegis-main-phase0","target":"branch","enforcement":"active"},
                      {"id":12,"name":"aegis-tags-v-phase0","target":"tag","enforcement":"active"}]'
  put "$P/rulesets/11" "$M_BASE"
  put "$P/rulesets/12" "$T_BASE"
  put "$P/rules/branches/main" '[{"type":"deletion","ruleset_id":11},{"type":"non_fast_forward","ruleset_id":11},{"type":"pull_request","ruleset_id":11}]'
  put "$P/vulnerability-alerts" ''
  put "$P/private-vulnerability-reporting" '{"enabled":true}'
  put "$P/actions/permissions" '{"enabled":true,"allowed_actions":"selected","sha_pinning_required":true}'
  put "$P/actions/permissions/selected-actions" '{"github_owned_allowed":true,"verified_allowed":false,"patterns_allowed":[]}'
  put "$P/actions/permissions/workflow" '{"default_workflow_permissions":"read","can_approve_pull_request_reviews":false}'
  put "$P/actions/permissions/fork-pr-contributor-approval" '{"approval_policy":"all_external_contributors"}'
  for e in actions/secrets actions/variables actions/runners; do put "$P/$e" '{"total_count":0}'; done
  put "$P/environments" '{"total_count":0,"environments":[]}'
  put "$P/contents/.github/CODEOWNERS" "{\"type\":\"file\",\"sha\":\"$SHA_A\"}"
  put "$P/contents/docs/governance/CODEOWNERS.proposed" "{\"type\":\"file\",\"sha\":\"$SHA_A\"}"
  put "$P/codeowners/errors" '{"errors":[]}'
}

# run [ENV=VAL ...] -- args : isolated env, stdin from /dev/null (not a tty)
run() {
  local envs=(); while [[ "$1" != "--" ]]; do envs+=("$1"); shift; done; shift
  OUT="$W/out"; ERR="$W/err"
  env -i PATH="$STUB:/usr/bin:/bin" HOME="$W" FIX="$FIX" "${envs[@]}" "$BASH" "$SCRIPT" "$@" >"$OUT" 2>"$ERR" </dev/null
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
M_B='{"id":11,"name":"aegis-main-phase0","target":"branch","enforcement":"active",
  "bypass_actors":[{"actor_id":99,"actor_type":"Integration","bypass_mode":"always"}],
  "conditions":{"ref_name":{"include":["~DEFAULT_BRANCH","refs/heads/release/*"],"exclude":[]}},
  "rules":[{"type":"required_status_checks","parameters":{"required_status_checks":[{"context":"ci"}],"strict_required_status_checks_policy":true}},
    {"type":"pull_request","parameters":{"required_approving_review_count":2,"dismiss_stale_reviews_on_push":false,
      "require_code_owner_review":true,"require_last_push_approval":true,"required_review_thread_resolution":false,
      "required_reviewers":[{"reviewer":{"id":7,"type":"Team"},"file_patterns":["*"],"minimum_approvals":1}]}}]}'
put "$P/rulesets/11" "$M_B"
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
T_C='{"id":12,"name":"aegis-tags-v-phase0","target":"tag","enforcement":"active",
  "conditions":{"ref_name":{"include":["refs/tags/v*"],"exclude":[]}},
  "rules":[{"type":"creation"},{"type":"update"},{"type":"deletion"},{"type":"non_fast_forward"}]}'
put "$P/rulesets/12" "$T_C"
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
M_E='{"id":11,"name":"aegis-main-phase0","target":"branch","enforcement":"active","bypass_actors":[],
  "conditions":{"ref_name":{"include":["~DEFAULT_BRANCH"],"exclude":["~DEFAULT_BRANCH","refs/heads/main","refs/heads/wip/*"]}},
  "rules":[{"type":"deletion"},{"type":"non_fast_forward"},
   {"type":"pull_request","parameters":{"required_approving_review_count":0,"dismiss_stale_reviews_on_push":true,
    "require_code_owner_review":false,"require_last_push_approval":false,"required_review_thread_resolution":true}}]}'
put "$P/rulesets/11" "$M_E"
run -- --verify; check "verify: exit 2" "$RC" 2; has "MISSING row" 'P0-1 +MISSING'
run -- ; B="$(body_of PUT "$P/rulesets/11")"
jqt "desired exclude is EMPTY (S3-SF1a)" '.conditions.ref_name.exclude==[]' "$B"
new_fixture
T_E='{"id":12,"name":"aegis-tags-v-phase0","target":"tag","enforcement":"active","bypass_actors":[],
  "conditions":{"ref_name":{"include":["refs/tags/v*"],"exclude":["refs/tags/v*"]}},
  "rules":[{"type":"creation"},{"type":"update"},{"type":"deletion"},{"type":"non_fast_forward"}]}'
put "$P/rulesets/12" "$T_E"
run -- --verify; check "tag exclude refs/tags/v*: verify exit 2" "$RC" 2

echo "(e2) S3-SF1: exclude must be EMPTY; effective rules must come from the main ruleset"
new_fixture; put "$P/rulesets/11" "$(jq -c '.conditions.ref_name.exclude=["refs/heads/*"]' <<<"$M_BASE")"
run -- --verify; check "main exclude refs/heads/*: exit 2" "$RC" 2; has "P0-1 MISSING" 'P0-1 +MISSING'
new_fixture; put "$P/rulesets/12" "$(jq -c '.conditions.ref_name.exclude=["refs/tags/*"]' <<<"$T_BASE")"
run -- --verify; check "tag exclude refs/tags/*: exit 2" "$RC" 2; has "P0-2 MISSING" 'P0-2 +MISSING'
new_fixture; put "$P/rules/branches/main" '[{"type":"deletion","ruleset_id":99},{"type":"non_fast_forward","ruleset_id":99},{"type":"pull_request","ruleset_id":99}]'
run -- --verify; check "effective rules only from another ruleset: exit 2" "$RC" 2; has "effective rule missing" 'effective rule missing'
new_fixture; put "$P/rules/branches/main" '[{"type":"deletion","ruleset_id":11},{"type":"non_fast_forward","ruleset_id":11},{"type":"pull_request","ruleset_id":99}]'
run -- --verify; check "one effective rule from another ruleset: exit 2" "$RC" 2
new_fixture; put "$P/rulesets/11" "$(jq -c '.conditions.ref_name.exclude=["refs/heads/wip/*"]' <<<"$M_BASE")"
run -- ; B="$(body_of PUT "$P/rulesets/11")"; jqt "dry-run PUT empties exclude (allowed: only tightens)" '.conditions.ref_name.exclude==[]' "$B"

echo "(e3) S3-N4/N6: refusals happen before any write"
new_fixture; put "$P/rulesets/12" "$(jq -c '.rules |= map(if .type=="update" then .parameters={"update_allows_fetch_and_merge":true} else . end)' <<<"$T_BASE")"
run -- ; check "tag update rule with parameters: exit 1" "$RC" 1; hasnt "no WOULD lines" 'WOULD'; has "refusal names the clause" 'managed_params_changed'
new_fixture; put "$P/rulesets/11" "$(jq -c '.bypass_actors=[{"actor_id":1,"actor_type":"Integration","bypass_mode":"always"}]' <<<"$M_BASE")"; put "$P/rulesets/12" "$(jq -c '.rules |= map(if .type=="update" then .parameters={"update_allows_fetch_and_merge":true} else . end)' <<<"$T_BASE")"
run -- ; check "main would be tightened, tag refused: exit 1" "$RC" 1; hasnt "no main PUT planned" 'WOULD'; nowrite "no write"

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
M_I='{"id":11,"name":"aegis-main-phase0","target":"branch","enforcement":"active","bypass_actors":[{"actor_id":1,"actor_type":"Integration","bypass_mode":"always"}],
  "conditions":{"ref_name":{"include":["~DEFAULT_BRANCH"],"exclude":[]}},"rules":[{"type":"deletion"}]}'
put "$P/rulesets/11" "$M_I"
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

# Function-level helpers: the script is sourced in a subshell; gh and jq are never shadowed
# before the source (the script unsets any inherited function), and PATH resolves to the stub.
src()  { ( source "$SCRIPT"; "$@" ); }
why()  { ( source "$SCRIPT"; rc=0; assert_no_weakening "$1" "$2" || rc=$?; echo "$rc:$WEAKEN_WHY" ); }
no_weaken() { src assert_no_weakening "$1" "$2" && echo ok || echo refused; }

echo "(l) S-SF1: one case per no-weakening clause (exact clause name must be reported)"
EP='{"enforcement":"active","bypass_actors":[],"conditions":{"ref_name":{"include":["a"],"exclude":["x"]}},
 "rules":[{"type":"deletion"},{"type":"update","parameters":{"update_allows_fetch_and_merge":true}},
  {"type":"pull_request","parameters":{"required_approving_review_count":2,"require_code_owner_review":false,
   "require_last_push_approval":false,"allowed_merge_methods":["merge","squash"],"custom":"x",
   "required_reviewers":[{"reviewer":{"id":7,"type":"Team"},"minimum_approvals":1},{"reviewer":{"id":8,"type":"Team"},"minimum_approvals":1}]}}]}'
mut() { jq -c "$1" <<<"$EP"; }
check "baseline identical: ok" "$(why "$EP" "$EP")" "0:"
check "(i) PR parameter key removed" "$(why "$EP" "$(mut 'del(.rules[2].parameters.require_last_push_approval)')")" "1:pr_keys_reduced"
check "(ii) one required_reviewers entry dropped" "$(why "$EP" "$(mut '.rules[2].parameters.required_reviewers |= .[:1]')")" "1:required_reviewers"
check "(ii) all required_reviewers emptied" "$(why "$EP" "$(mut '.rules[2].parameters.required_reviewers=[]')")" "1:required_reviewers"
check "(ii) an extra reviewer is allowed" "$(why "$EP" "$(mut '.rules[2].parameters.required_reviewers += [{"reviewer":{"id":9,"type":"Team"},"minimum_approvals":1}]')")" "0:"
check "(iii) merge method added" "$(why "$EP" "$(mut '.rules[2].parameters.allowed_merge_methods += ["rebase"]')")" "1:merge_methods_widened"
check "(iii) merge methods narrowed is allowed" "$(why "$EP" "$(mut '.rules[2].parameters.allowed_merge_methods=["merge"]')")" "0:"
check "(iv) new exclude pattern" "$(why "$EP" "$(mut '.conditions.ref_name.exclude += ["y"]')")" "1:exclude_added"
check "(iv) fewer excludes is allowed" "$(why "$EP" "$(mut '.conditions.ref_name.exclude=[]')")" "0:"
check "(v) enforcement evaluate" "$(why "$EP" "$(mut '.enforcement="evaluate"')")" "1:enforcement_downgraded"
check "(v) enforcement disabled" "$(why "$EP" "$(mut '.enforcement="disabled"')")" "1:enforcement_downgraded"
check "(v) disabled -> active is allowed" "$(why "$(mut '.enforcement="disabled"')" "$EP")" "0:"
check "(vi) managed non-PR rule parameter changed" "$(why "$EP" "$(mut '.rules[1].parameters.update_allows_fetch_and_merge=false')")" "1:managed_params_changed"
check "(vi) managed non-PR rule parameters dropped" "$(why "$EP" "$(mut 'del(.rules[1].parameters)')")" "1:managed_params_changed"
check "(vi) PR non-tightenable parameter changed" "$(why "$EP" "$(mut '.rules[2].parameters.custom="y"')")" "1:managed_params_changed"
check "unparseable input is refused" "$(why 'not json' "$EP")" "1:unreadable_input"

echo "(m) S-SF2: builder + assertion together across the fixtures; static PUT guard"
for nm in M_BASE M_B M_E M_I; do
  d="$(src build_desired_main "${!nm}")"
  check "main builder + assertion: $nm" "$(no_weaken "${!nm}" "$d")" ok
  jqt "main builder: $nm desired is active with empty bypass" '.enforcement=="active" and .bypass_actors==[]' "$d"
done
d="$(src build_desired_main '{}')"; jqt "main builder: empty existing creates PR+deletion+no-force-push" '[.rules[].type]|sort==["deletion","non_fast_forward","pull_request"]' "$d"
T_ADMIN="$(jq -c '.bypass_actors=[{"actor_id":5,"actor_type":"RepositoryRole","bypass_mode":"always"}]' <<<"$T_BASE")"
T_MIXED="$(jq -c '.bypass_actors=[{"actor_id":5,"actor_type":"RepositoryRole","bypass_mode":"always"},{"actor_id":99,"actor_type":"Integration","bypass_mode":"always"}]' <<<"$T_BASE")"
for nm in T_BASE T_ADMIN T_MIXED T_C T_E; do
  d="$(src build_desired_tag "${!nm}")"
  check "tag builder + assertion: $nm" "$(no_weaken "${!nm}" "$d")" ok
done
jqt "tag builder: empty existing -> EMPTY bypass" '.bypass_actors==[]' "$(src build_desired_tag '{}')"
jqt "tag builder: existing empty stays empty" '.bypass_actors==[]' "$(src build_desired_tag "$T_BASE")"
jqt "tag builder: Repository role kept, Integration dropped" '[.bypass_actors[]|.actor_type]==["RepositoryRole"]' "$(src build_desired_tag "$T_MIXED")"
jqt "tag builder: bypass absent -> []" '.bypass_actors==[]' "$(src build_desired_tag "$T_C")"
jqt "tag builder: tag exclude of refs/tags/v* removed" '.conditions.ref_name.exclude==[]' "$(src build_desired_tag "$T_E")"
check "no hard-coded admin role id remains" "$(grep -cw 'ADMIN_ROLE_ID' "$SCRIPT")" 0
# Static guard (S3-N6): both assert_no_weakening calls (each dying on refusal) precede the first
# do_write call site, and there are exactly two ruleset PUT call sites.
nput="$(grep -cE '^[[:space:]]*do_write .* PUT .*rulesets/' "$SCRIPT")"
last_assert="$(grep -nE '^[^#]*assert_no_weakening .*\|\| die' "$SCRIPT" | tail -n1 | cut -d: -f1)"
first_write="$(grep -nE '^[^#]*do_write [A-Z0-9-]+ (PUT|POST|PATCH)' "$SCRIPT" | head -n1 | cut -d: -f1)"
check "ruleset PUT call sites found (not vacuous)" "$nput" 2
check "two assert_no_weakening calls that die" "$(grep -cE '^[^#]*assert_no_weakening .*\|\| die' "$SCRIPT")" 2
check "all assertions precede the first write" "$([[ -n "$last_assert" && -n "$first_write" && "$last_assert" -lt "$first_write" ]] && echo yes || echo no)" yes
check "pinning read-back keyed to the actions-permissions PUT result" "$(grep -c 'PERM_RESULT" == "OK"' "$SCRIPT")" 1
check "no direct api_write to rulesets" "$(grep -cE 'api_write .*rulesets' "$SCRIPT")" 0
check "no DELETE writes anywhere" "$(grep -cE '(do_write|api_write) .* DELETE ' "$SCRIPT")" 0
check "gh -X only inside api_write" "$(grep -c 'gh api -X' "$SCRIPT")" 2

echo "(n) S-SF3: tag ruleset bypass handling"
new_fixture; put "$P/rulesets" '[{"id":11,"name":"aegis-main-phase0","target":"branch","enforcement":"active"}]'
run -- ; check "tag absent: dry-run exit 0" "$RC" 0
B="$(body_of POST "$P/rulesets")"
jqt "POST creates the tag ruleset with EMPTY bypass" '.target=="tag" and .bypass_actors==[]' "$B"
hasnt "no role id in any WOULD body" '"actor_id"'
has "MANUAL P0-2 row names Repository admin and F01-A02" 'P0-2 +MANUAL.*EMPTY.*Repository admin.*F01-A02'
new_fixture; put "$P/rulesets/12" "$T_MIXED"
run -- ; B="$(body_of PUT "$P/rulesets/12")"
jqt "existing mixed bypass narrowed to the role entry only" '[.bypass_actors[]|.actor_type]==["RepositoryRole"]' "$B"
run -- --verify; check "mixed bypass: verify exit 2" "$RC" 2
new_fixture; put "$P/rulesets/12" "$T_ADMIN"
run -- --verify; check "role bypass actor_id 5, no flag: not exit 0 (S3-SF2)" "$RC" 3; has "needs UI evidence row" 'P0-2 +UNSUPPORTED.*needs UI evidence: confirm only Repository admin'
has "MANUAL row built from the EXISTING ruleset" 'P0-2 +MANUAL.*ids: 5.*F01-A02'
new_fixture; put "$P/rulesets/12" "$(jq -c '.bypass_actors=[{"actor_id":4,"actor_type":"RepositoryRole","bypass_mode":"always"}]' <<<"$T_BASE")"
run -- --verify; check "actor_id 4, no flag: exit 3" "$RC" 3
run -- --verify --tag-admin-role-id 5; check "actor_id 4 with flag 5: exit 3" "$RC" 3
new_fixture; put "$P/rulesets/12" "$T_ADMIN"
run -- --verify --tag-admin-role-id 5; check "actor_id 5 with --tag-admin-role-id 5: exit 0" "$RC" 0; has "OK row" 'P0-2 +OK.*role id 5'
put "$P/rulesets/12" "$(jq -c '.bypass_actors+=[{"actor_id":6,"actor_type":"RepositoryRole","bypass_mode":"always"}]' <<<"$T_ADMIN")"
run -- --verify --tag-admin-role-id 5; check "one entry differs from the flag: exit 3" "$RC" 3
new_fixture; run -- --verify; check "empty tag bypass list: exit 0" "$RC" 0
run -- --verify --tag-admin-role-id 5x; check "non-digit role id: exit 64" "$RC" 64
run -- --verify --tag-admin-role-id; check "missing role id: exit 64" "$RC" 64
new_fixture; run -- --verify; has "absent/empty MANUAL row" 'P0-2 +MANUAL.*EMPTY'
new_fixture; put "$P/rulesets" '[{"id":11,"name":"aegis-main-phase0","target":"branch","enforcement":"active"}]'
run -- --verify; check "tag absent: verify exit 2" "$RC" 2; has "S3-N2 MANUAL row says absent" 'P0-2 +MANUAL.*absent'
new_fixture; put "$P/rulesets/12" "$(jq -c '.bypass_actors=[{"actor_id":99,"actor_type":"Integration","bypass_mode":"always"}]' <<<"$T_BASE")"
run -- ; B="$(body_of PUT "$P/rulesets/12")"; jqt "only non-role bypass -> []" '.bypass_actors==[]' "$B"

echo "(o) S-SF5: identity mismatches abort with no writes"
for spec in 'id|.id=1' 'name|.full_name="other/Aegis"' 'branch|.default_branch="trunk"'; do
  nm="${spec%%|*}"; f="${spec#*|}"
  for mode in "" --verify; do
    new_fixture; put "$P" "$(jq -c "$f" "$FIX/${P//\//__}.json")"
    run -- $mode; check "repo $nm mismatch ${mode:-dry-run}: exit 1" "$RC" 1; has "ABORT message ($nm)" 'ABORT: (repository|default branch)'
    hasnt "no WOULD/APPLIED ($nm)" 'WOULD|APPLIED'; nowrite "no write ($nm)"
    check "only user+repo read before abort ($nm)" "$(grep -c '^GET' "$FIX/calls.log")" 2
  done
done

echo "(p) S-SF5: wrong login under --apply"
check "guard function refuses a foreign login" "$( ( source "$SCRIPT"; require_owner_login someone-else ) >/dev/null 2>&1; echo $? )" 1
check "guard function accepts the owner" "$( ( source "$SCRIPT"; require_owner_login gypsy5oul ) >/dev/null 2>&1; echo $? )" 0
if script -qec 'test -t 0' /dev/null </dev/null >/dev/null 2>&1; then
  pty_apply() {   # $1 = text typed on the pseudo-terminal
    OUT="$W/out"; ERR="$W/err"; : >"$ERR"
    local cmd; cmd="$(printf '%q %q --apply' "$BASH" "$SCRIPT")"
    env -i PATH="$STUB:/usr/bin:/bin" HOME="$W" FIX="$FIX" script -qec "$cmd" /dev/null <<<"$1" >"$OUT" 2>&1
    RC=$?
  }
  new_fixture; put user '{"login":"someone-else","plan":{"name":"free"}}'
  pty_apply "gypsy5oul/Aegis"; check "pty: wrong login: exit 1" "$RC" 1; has "pty: names the required account" 'requires the account gypsy5oul'
  hasnt "pty: no APPLIED" 'APPLIED'; nowrite "pty: no write"
  new_fixture; pty_apply "not-the-name"; check "pty: wrong confirmation: exit 1" "$RC" 1; has "pty: nothing changed" 'nothing changed'; nowrite "pty: no write (confirmation)"
  new_fixture; put "$P/rulesets/11" "$M_I"; put "$P/rulesets/12" "$(jq -c '.rules |= map(if .type=="update" then .parameters={"update_allows_fetch_and_merge":true} else . end)' <<<"$T_BASE")"
  pty_apply "gypsy5oul/Aegis"; check "pty: tag refused, correct confirmation: exit 1" "$RC" 1; has "pty: refusal reported" 'would weaken'
  hasnt "pty: no APPLIED" 'APPLIED'; nowrite "pty: no main PUT attempted (S3-N6)"
else
  echo "  SKIP pty cases: script(1) cannot allocate a pseudo-terminal here (guard function cases above still ran)"
fi

echo "(q) S-SF5: token canary"
CAN="SYNTHETIC_CANARY_123"
new_fixture
run GH_TOKEN="$CAN" GH_DEBUG=api DEBUG=1 -- ; check "canary dry-run: exit 0" "$RC" 0
check "canary absent from stdout and stderr (dry-run)" "$(cat "$OUT" "$ERR" | grep -c "$CAN")" 0
check "gh never saw GH_DEBUG/DEBUG" "$(grep -c DEBUG-ENV-SEEN "$FIX/calls.log")" 0
run GH_TOKEN="$CAN" GH_DEBUG=api DEBUG=1 -- --verify; check "canary absent (verify)" "$(cat "$OUT" "$ERR" | grep -c "$CAN")" 0
fail_with "$P/rulesets/11" "gh: Server Error (HTTP 500)"
run GH_TOKEN="$CAN" GH_DEBUG=api DEBUG=1 -- ; check "canary absent (abort path)" "$(cat "$OUT" "$ERR" | grep -c "$CAN")" 0
check "control: the stub WOULD leak under GH_DEBUG" "$(GH_TOKEN="$CAN" GH_DEBUG=api FIX="$FIX" "$STUB/gh" api user 2>&1 >/dev/null | grep -c "$CAN")" 1
echo "(q2) inherited shell functions are discarded"
new_fixture; rm -f "$W/evil.log"
run 'BASH_FUNC_gh%%=() { echo evil >>"$W/evil.log"; }' 'BASH_FUNC_jq%%=() { echo evil >>"$W/evil.log"; }' W="$W" -- ; check "exported gh/jq functions ignored: exit 0" "$RC" 0
check "evil function never ran" "$([[ -e "$W/evil.log" ]] && echo ran || echo clean)" clean

echo "(r) S-SF5: verify with every section non-compliant never writes"
new_fixture
put "$P/rulesets" '[]'
put "$P" "$(jq -c '.allow_auto_merge=true | .security_and_analysis={"secret_scanning":{"status":"disabled"},"secret_scanning_push_protection":{"status":"disabled"}}' "$FIX/${P//\//__}.json")"
fail_with "$P/vulnerability-alerts" "gh: Not Found (HTTP 404)"
put "$P/private-vulnerability-reporting" '{"enabled":false}'
put "$P/actions/permissions" '{"enabled":true,"allowed_actions":"all","sha_pinning_required":false}'
put "$P/actions/permissions/workflow" '{"default_workflow_permissions":"write","can_approve_pull_request_reviews":true}'
put "$P/actions/permissions/fork-pr-contributor-approval" '{"approval_policy":"first_time_contributors"}'
put "$P/rules/branches/main" '[]'
fail_with "$P/contents/.github/CODEOWNERS" "gh: Not Found (HTTP 404)"
run -- --verify; check "all non-compliant: exit 2" "$RC" 2
hasnt "no WOULD" 'WOULD'; hasnt "no APPLIED" 'APPLIED'; nowrite "no write attempt"
check "no -X in the stub log" "$(grep -c -- '-X' "$FIX/calls.log")" 0
check "many MISSING rows reported" "$([[ "$(grep -c 'MISSING' "$OUT")" -ge 8 ]] && echo yes || echo no)" yes

echo "(s) exit 3 wording, pagination, pinning read-back endpoint"
new_fixture; put "$P/actions/permissions" '{"enabled":true,"allowed_actions":"selected"}'
run -- --verify; check "exit 3" "$RC" 3; has "says exit 3 is not a PASS" 'Exit 3 is NOT a PASS'; has "asks for UI evidence" 'UI evidence'
new_fixture
jq -nc '[range(0;100)|{id:(1000+.),name:("other-\(.)"),target:"branch",enforcement:"active"}]' >"$FIX/${P//\//__}__rulesets.json"
put "$P/rulesets" "$(cat "$FIX/${P//\//__}__rulesets.json")"
printf '%s' '[{"id":11,"name":"aegis-main-phase0","target":"branch","enforcement":"active"},{"id":12,"name":"aegis-tags-v-phase0","target":"tag","enforcement":"active"}]' >"$FIX/${P//\//__}__rulesets.p2.json"
run -- ; check "paged list: exit 0" "$RC" 0
has "main ruleset on page 2 found" 'P0-1 +OK.*id 11'; has "tag ruleset on page 2 found" 'P0-2 +OK.*id 12'
hasnt "no duplicate create" 'WOULD POST /repos/gypsy5oul/Aegis/rulesets'
check "page 2 was requested" "$(grep -c 'page=2' "$FIX/calls.log")" 1
check "page 3 was not requested (page 2 short)" "$(grep -c 'page=3' "$FIX/calls.log")" 0
: >"$W/rb.log"
r="$( ( source "$SCRIPT"; gh() { printf '%s\n' "${@: -1}" >>"$W/rb.log"; echo '{"sha_pinning_required":true}'; }; readback_pinning; printf '%s\n' "${REPORT[0]}" ) )"
check "read-back reads the permissions endpoint" "$(cat "$W/rb.log")" "$P/actions/permissions"
if grep -q 'OK .*read-back' <<<"$r"; then ok "read-back OK row when pinned"; else bad "read-back row: $r"; fi
r="$( ( source "$SCRIPT"; gh() { echo '{"sha_pinning_required":false}'; }; readback_pinning; echo "NC=$NONCOMPLIANT" ) )"
if grep -q 'FAILED' <<<"$r" && grep -q 'NC=1' <<<"$r"; then ok "read-back FAILED row when not pinned"; else bad "read-back unpinned: $r"; fi

NEW_START=$((PASS+FAIL))
CO="$P/contents/.github/CODEOWNERS"; PR_="$P/contents/docs/governance/CODEOWNERS.proposed"; CE="$P/codeowners/errors"
file_json() { printf '{"type":"file","sha":"%s"}' "$1"; }

echo "(t) GOV-03: P0-5 fails closed"
new_fixture; run -- --verify
check "t1 valid everything: verify exit 0" "$RC" 0; has "t1 P0-5 OK row" 'P0-5   OK'
# p05 NAME : after the fixture was mutated, expect a REVIEW row, no OK row, exit 2
p05() { run -- --verify; check "$1: exit 2" "$RC" 2; hasnt "$1: no P0-5 OK row" 'P0-5   OK'; has "$1: P0-5 REVIEW row" 'P0-5   REVIEW'; }
new_fixture; put "$CE" '{}';                       p05 "t2 errors property missing"
new_fixture; put "$CE" '{"errors":null}';          p05 "t3 errors null"
new_fixture; put "$CE" '{"errors":{}}';            p05 "t4 errors object"
new_fixture; put "$CE" '{"errors":"none"}';        p05 "t5 errors string"
new_fixture; put "$CE" '{"errors":[{"line":1,"kind":"Invalid owner"}]}'; p05 "t6 errors non-empty array"
new_fixture; put "$CE" '[]';                       p05 "t7 errors top-level array"
new_fixture; put "$CE" 'not json';                 p05 "t8 errors body not JSON"
new_fixture; fail_with "$CE" "gh: Server Error (HTTP 500)"; p05 "t9 errors HTTP 500"
new_fixture; fail_with "$CE" "gh: Forbidden (HTTP 403)";    p05 "t10 errors HTTP 403"
new_fixture; fail_with "$CE" "gh: Not Found (HTTP 404)";    p05 "t11 errors HTTP 404"
new_fixture; put "$CE" '{"errors":[],"extra":1}'; run -- --verify; check "t12 extra properties with empty errors array: still OK, exit 0" "$RC" 0
i=20
for side in main prop; do
  if [[ $side == main ]]; then F="$CO"; else F="$PR_"; fi
  new_fixture; put "$F" '{"type":"file"}';                                   p05 "t$((i++)) $side sha missing"
  new_fixture; put "$F" '{"type":"file","sha":null}';                         p05 "t$((i++)) $side sha null"
  new_fixture; put "$F" "$(file_json "$(printf 'g%.0s' $(seq 1 40))")";       p05 "t$((i++)) $side sha non-hex"
  new_fixture; put "$F" "$(file_json "${SHA_A:1}")";                          p05 "t$((i++)) $side sha 39 chars"
  new_fixture; put "$F" "$(file_json "${SHA_A}a")";                           p05 "t$((i++)) $side sha 41 chars"
  new_fixture; put "$F" "$(file_json "$(printf 'A%.0s' $(seq 1 40))")";       p05 "t$((i++)) $side sha upper case"
  new_fixture; put "$F" '{"type":"file","sha":12}';                           p05 "t$((i++)) $side sha number"
  new_fixture; put "$F" "{\"type\":\"dir\",\"sha\":\"$SHA_A\"}";              p05 "t$((i++)) $side type not file"
  new_fixture; put "$F" "{\"sha\":\"$SHA_A\"}";                               p05 "t$((i++)) $side type missing"
  new_fixture; put "$F" "[{\"type\":\"file\",\"sha\":\"$SHA_A\"}]";           p05 "t$((i++)) $side top-level array"
  new_fixture; put "$F" 'not json';                                           p05 "t$((i++)) $side body not JSON"
  new_fixture; fail_with "$F" "gh: Server Error (HTTP 500)";                  p05 "t$((i++)) $side HTTP 500"
  new_fixture; fail_with "$F" "gh: Forbidden (HTTP 403)";                     p05 "t$((i++)) $side HTTP 403"
done
new_fixture; put "$PR_" "$(file_json "$SHA_B")"; p05 "t60 SHAs differ (proposal not identical)"
new_fixture; fail_with "$PR_" "gh: Not Found (HTTP 404)"; p05 "t61 proposal file cannot be read (404)"
new_fixture; fail_with "$CO" "gh: Not Found (HTTP 404)"
run -- --verify; check "t62 CODEOWNERS absent: exit 2" "$RC" 2; has "t62 P0-5 MANUAL row" 'P0-5   MANUAL'; hasnt "t62 no P0-5 OK row" 'P0-5   OK'
new_fixture; put "$CO" "$(file_json "$SHA_B")"; put "$PR_" "$(file_json "$SHA_B")"; run -- --verify
check "t63 equal valid SHAs other than A: exit 0" "$RC" 0; has "t63 P0-5 OK row" 'P0-5   OK'
new_fixture; put "$CE" '{}'; run --
check "t64 dry-run with missing errors property: exit 0" "$RC" 0; hasnt "t64 no P0-5 OK row" 'P0-5   OK'

echo "(u) GOV-04: RDY rows, repository Actions secrets"
rdy() { has "$1" "RDY    $2 +$3"; }
new_fixture; run -- --verify
check "u1 verify exit 0" "$RC" 0
rdy "u1 secrets 0 CLEAR" CLEAR 'repository Actions secrets: 0'
new_fixture; put "$P/actions/secrets" '{"total_count":3,"secrets":[{"name":"CANARY_SECRET_NAME"}]}'; run -- --verify
rdy "u2 secrets 3 ATTENTION" ATTENTION 'repository Actions secrets: 3\b.*RISK-06 B3'
hasnt "u2 CANARY name never printed" 'CANARY_SECRET_NAME'; check "u2 canary absent from stderr" "$(grep -c CANARY "$ERR")" 0
hasnt "u2 no INV row for actions/secrets" 'INV +INFO +actions/secrets'; nowrite "u2 no write"
for code in 403 500 404; do
  new_fixture; fail_with "$P/actions/secrets" "gh: Error (HTTP $code)"; run -- --verify
  rdy "u3 secrets HTTP $code UNKNOWN" UNKNOWN 'repository Actions secrets: not readable'
  check "u3 secrets HTTP $code: exit 0 (RDY never affects it)" "$RC" 0
done
n=0
for body in '[]' '{}' '{"total_count":"3"}' '{"total_count":-1}' '{"total_count":1.5}' '{"total_count":null}' '{"total_count":true}' 'not json' '"x"' '[{"total_count":1}]'; do
  n=$((n+1)); new_fixture; put "$P/actions/secrets" "$body"; run -- --verify
  rdy "u4.$n secrets malformed $body" UNKNOWN 'repository Actions secrets: malformed response'
  hasnt "u4.$n no INV row for actions/secrets" 'INV +INFO +actions/secrets'
done

echo "(v) GOV-04: RDY rows, environment secrets"
env_setup() {
  put "$P/environments" '{"total_count":2,"environments":[{"name":"prod env"},{"name":"staging"}]}'
  put "$P/environments/prod%20env/secrets" '{"total_count":0,"secrets":[]}'
  put "$P/environments/staging/secrets" '{"total_count":0,"secrets":[]}'
}
new_fixture; run -- --verify
rdy "v1 no environments CLEAR" CLEAR 'environment secrets: no environments'
new_fixture; env_setup; run -- --verify
rdy "v2 all zero CLEAR" CLEAR 'environment secrets: 0 across 2 environment\(s\)'
check "v2 name URL-encoded in the request" "$(grep -c '^GET .*environments/prod%20env/secrets' "$FIX/calls.log")" 1
check "v2 second environment requested" "$(grep -c '^GET .*environments/staging/secrets' "$FIX/calls.log")" 1
hasnt "v2 environment names never printed" 'prod env|staging'
new_fixture; env_setup; put "$P/environments/staging/secrets" '{"total_count":2,"secrets":[{"name":"CANARY_SECRET_NAME"},{"name":"CANARY_2"}]}'; run -- --verify
rdy "v3 one environment with secrets ATTENTION" ATTENTION 'environment secrets:.*RISK-06 B3'
hasnt "v3 no CLEAR environment row" 'RDY    CLEAR +environment secrets'
hasnt "v3 CANARY never printed" 'CANARY'; check "v3 exit 0" "$RC" 0; nowrite "v3 no write"
for code in 403 500 404; do
  new_fixture; env_setup; fail_with "$P/environments/staging/secrets" "gh: Error (HTTP $code)"; run -- --verify
  rdy "v4 per-environment read HTTP $code UNKNOWN" UNKNOWN 'environment secrets:'
  hasnt "v4 HTTP $code: no CLEAR environment row" 'RDY    CLEAR +environment secrets'
done
n=0
for body in '[]' '{}' '{"total_count":"1"}' '{"total_count":-1}' 'not json' '{"total_count":null}'; do
  n=$((n+1)); new_fixture; env_setup; put "$P/environments/prod%20env/secrets" "$body"; run -- --verify
  rdy "v5.$n per-environment malformed $body UNKNOWN" UNKNOWN 'environment secrets:'
  hasnt "v5.$n no CLEAR environment row" 'RDY    CLEAR +environment secrets'
done
for code in 403 500; do
  new_fixture; fail_with "$P/environments" "gh: Error (HTTP $code)"; run -- --verify
  rdy "v6 environment list HTTP $code UNKNOWN" UNKNOWN 'environment secrets:'
done
n=0
for body in '[]' '{}' 'not json' '{"total_count":1}' '{"environments":[]}' '{"total_count":"1","environments":[{"name":"a"}]}' '{"total_count":0,"environments":{}}' '{"total_count":0,"environments":null}' '{"total_count":-1,"environments":[]}'; do
  n=$((n+1)); new_fixture; put "$P/environments" "$body"; run -- --verify
  rdy "v7.$n environment list malformed $body UNKNOWN" UNKNOWN 'environment secrets:'
  hasnt "v7.$n no CLEAR environment row" 'RDY    CLEAR +environment secrets'
done
new_fixture; env_setup; put "$P/environments" '{"total_count":3,"environments":[{"name":"prod env"},{"name":"staging"}]}'; run -- --verify
rdy "v8 total_count above the array length UNKNOWN" UNKNOWN 'environment secrets:'
hasnt "v8 no CLEAR environment row" 'RDY    CLEAR +environment secrets'

echo "(w) GOV-04: RDY rows, self-hosted runners"
new_fixture; run -- --verify; rdy "w1 runners 0 CLEAR" CLEAR 'self-hosted runners: 0'
new_fixture; put "$P/actions/runners" '{"total_count":2,"runners":[{"name":"CANARY_RUNNER_NAME"}]}'; run -- --verify
rdy "w2 runners 2 BLOCKED" BLOCKED 'self-hosted runners: 2\b.*RISK-06 B1'
hasnt "w2 CANARY runner name never printed" 'CANARY_RUNNER_NAME'; hasnt "w2 no INV row for actions/runners" 'INV +INFO +actions/runners'
check "w2 exit 0 (BLOCKED readiness is not a settings failure)" "$RC" 0; nowrite "w2 no write"
for code in 403 500 404; do
  new_fixture; fail_with "$P/actions/runners" "gh: Error (HTTP $code)"; run -- --verify
  rdy "w3 runners HTTP $code UNKNOWN" UNKNOWN 'self-hosted runners: not readable'
done
n=0
for body in '[]' '{}' '{"total_count":"2"}' '{"total_count":-1}' '{"total_count":1.5}' '{"total_count":null}' 'not json' '"x"'; do
  n=$((n+1)); new_fixture; put "$P/actions/runners" "$body"; run -- --verify
  rdy "w4.$n runners malformed $body" UNKNOWN 'self-hosted runners: malformed response'
  hasnt "w4.$n no INV row for actions/runners" 'INV +INFO +actions/runners'
done

echo "(x) GOV-04: always-present ATTEST rows"
for mode in --verify ""; do
  new_fixture; run -- $mode
  rdy "x1 OIDC ATTEST (${mode:-dry-run})" ATTEST 'cloud identity \(OIDC\) trust cannot be verified from GitHub.*RISK-06 B5'
  rdy "x2 Part A ATTEST (${mode:-dry-run})" ATTEST 'RISK-06 Part A'
done
new_fixture; fail_with "$P/actions/secrets" "gh: Error (HTTP 500)"; fail_with "$P/actions/runners" "gh: Error (HTTP 500)"; fail_with "$P/environments" "gh: Error (HTTP 500)"; run -- --verify
rdy "x3 OIDC ATTEST even when every read fails" ATTEST 'cloud identity \(OIDC\)'; rdy "x3 Part A ATTEST even when every read fails" ATTEST 'RISK-06 Part A'

echo "(y) GOV-04: summary lines and the unchanged exit-code contract"
new_fixture; run -- --verify
check "y1 compliant: exit 0" "$RC" 0; has "y1 COMPLIANT" '^CONFIGURATION COMPLIANCE: COMPLIANT$'
has "y1 readiness not established" '^IMPLEMENTATION READINESS: NOT ESTABLISHED$'; has "y1 disclaimer" 'does not establish RISK-06 or A02 readiness'
check "y1 exactly one compliance line" "$(grep -c '^CONFIGURATION COMPLIANCE: ' "$OUT")" 1
check "y1 summary after the last report row" "$(awk '/^RDY /{r=NR} /^CONFIGURATION COMPLIANCE: /{c=NR} /^IMPLEMENTATION READINESS: /{i=NR} END{print (r>0 && c>r && i>r) ? "yes" : "no"}' "$OUT")" yes
new_fixture; put "$P/private-vulnerability-reporting" '{"enabled":false}'; run -- --verify
check "y2 non-compliant: exit 2" "$RC" 2; has "y2 NON-COMPLIANT" '^CONFIGURATION COMPLIANCE: NON-COMPLIANT$'; has "y2 readiness line" '^IMPLEMENTATION READINESS: NOT ESTABLISHED$'
rdy "y2 readiness rows still CLEAR" CLEAR 'repository Actions secrets: 0'
new_fixture; put "$P/actions/permissions" '{"enabled":true,"allowed_actions":"selected"}'; run -- --verify
check "y3 only unsupported: exit 3" "$RC" 3; has "y3 wording" '^CONFIGURATION COMPLIANCE: COMPLIANT EXCEPT UNSUPPORTED ROWS \(NOT A PASS\)$'; has "y3 readiness line" '^IMPLEMENTATION READINESS: NOT ESTABLISHED$'
new_fixture; run --
check "y4 dry-run: exit 0" "$RC" 0; has "y4 NOT EVALUATED" '^CONFIGURATION COMPLIANCE: NOT EVALUATED \(dry run\)$'
has "y4 readiness line" '^IMPLEMENTATION READINESS: NOT ESTABLISHED$'; has "y4 disclaimer" 'does not establish RISK-06 or A02 readiness'
new_fixture; put "$P/private-vulnerability-reporting" '{"enabled":false}'; run --
check "y5 dry-run with pending changes: exit 0" "$RC" 0; has "y5 NOT EVALUATED" '^CONFIGURATION COMPLIANCE: NOT EVALUATED \(dry run\)$'
new_fixture; put "$P/actions/secrets" '{"total_count":4}'; put "$P/actions/runners" '{"total_count":1}'; env_setup
put "$P/environments/staging/secrets" '{"total_count":1}'; run -- --verify
check "y6 compliant settings, secrets and runners present: exit 0" "$RC" 0
has "y6 COMPLIANT" '^CONFIGURATION COMPLIANCE: COMPLIANT$'; rdy "y6 runner row BLOCKED" BLOCKED 'self-hosted runners: 1'
rdy "y6 secrets row ATTENTION" ATTENTION 'repository Actions secrets: 4'; has "y6 readiness NOT ESTABLISHED" '^IMPLEMENTATION READINESS: NOT ESTABLISHED$'; nowrite "y6 no write"
new_fixture; put "$P/actions/secrets" '{"total_count":4}'; put "$P/actions/runners" '{"total_count":1}'; run --
check "y7 dry-run with secrets and runners: exit 0" "$RC" 0; nowrite "y7 no write"
new_fixture; for e in actions/secrets actions/runners environments; do fail_with "$P/$e" "gh: Error (HTTP 500)"; done; run -- --verify
check "y8 every readiness read failing, settings compliant: exit 0" "$RC" 0; has "y8 COMPLIANT" '^CONFIGURATION COMPLIANCE: COMPLIANT$'
new_fixture; for e in actions/secrets actions/runners environments; do put "$P/$e" 'not json'; done; run -- --verify
check "y9 every readiness body malformed, settings compliant: exit 0" "$RC" 0; has "y9 COMPLIANT" '^CONFIGURATION COMPLIANCE: COMPLIANT$'
new_fixture; fail_with "$P/rulesets/11" "gh: Server Error (HTTP 500)"; run -- --verify
check "y10 aborted run: exit 1" "$RC" 1; hasnt "y10 no COMPLIANT claim on abort" 'CONFIGURATION COMPLIANCE: COMPLIANT'
echo "(z) GOV-04: inventory rows and call hygiene"
new_fixture; run -- --verify
hasnt "z1 no INV row for actions/secrets" 'INV +INFO +actions/secrets'; hasnt "z1 no INV row for actions/runners" 'INV +INFO +actions/runners'
has "z1 INV row for actions/variables remains" 'INV +INFO +actions/variables'
nowrite "z1 no write"; check "z1 no -X in the stub log" "$(grep -c -- '-X' "$FIX/calls.log")" 0
check "z1 secrets endpoint read once" "$(grep -c '^GET .*/actions/secrets' "$FIX/calls.log")" 1
check "z1 runners endpoint read once" "$(grep -c '^GET .*/actions/runners' "$FIX/calls.log")" 1
NEW_COUNT=$((PASS+FAIL-NEW_START))
echo "new GOV-03/GOV-04 assertions: $NEW_COUNT"

echo
echo "passed=$PASS failed=$FAIL"
[[ $FAIL -eq 0 ]]
