#!/bin/bash
set -euo pipefail

# Pre-push privacy & sanitization gate for GOUDANview (macOS Bash 3.2 compatible).
# Usage:
#   bash scripts/pre-push-privacy-check.sh          # checks worktree, index, and HEAD
#   bash scripts/pre-push-privacy-check.sh rev1 ... # also checks exact commit revisions/ranges

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
REPO_ROOT="$(cd "${SCRIPT_DIR}/.." && pwd)"
cd "$REPO_ROOT"

FAILURES=0

fail() {
    echo "PRIVACY GATE FAILED: $1" >&2
    FAILURES=$((FAILURES + 1))
}

# Patterns that must never appear in committed or staged files
FORBIDDEN_PATH_REGEX='(^|/)(dist/|\.build/|\.DS_Store$|.*\.app(/|$)|.*\.dmg$|.*\.zip$|.*\.pkg$|.*\.p12$|.*\.pem$|.*\.key$|.*\.mobileprovision$|data\.json$|workbench\.json$|task-calendar-v5\.json$|deadlines\.json$|QuotaViewFeedbackQQ\.jpg$)'
SECRET_PATTERN='(-----BEGIN[[:space:]]+([A-Z0-9]+[[:space:]]+)?PRIVATE KEY-----|ghp_[A-Za-z0-9]{20,}|gho_[A-Za-z0-9]{20,}|github_pat_[A-Za-z0-9_]{20,}|(^|[^A-Za-z0-9_])sk-[A-Za-z0-9_-]{20,}|AIza[0-9A-Za-z_-]{35}|xox[baprs]-[0-9A-Za-z-]{10,}|AKIA[0-9A-Z]{16})'
LOCAL_PATH_PATTERN='/Users/[A-Za-z0-9._-]+/'

check_path_list() {
    local scope="$1"
    local path
    while IFS= read -r path; do
        [[ -z "$path" ]] && continue
        if printf '%s\n' "$path" | grep -Eq "$FORBIDDEN_PATH_REGEX"; then
            fail "Forbidden file path in ${scope}: ${path}"
        fi
    done
}

git_grep_must_be_empty() {
    local scope="$1"
    local label="$2"
    local pattern="$3"
    shift 3

    local output=""
    local rc=0
    output="$(git -c core.quotepath=false grep -nI -E -e "$pattern" "$@" 2>&1)" || rc=$?
    if [[ "$rc" -eq 0 ]]; then
        fail "${label} detected in ${scope}:"
        printf '%s\n' "$output" | head -n 20 >&2
    elif [[ "$rc" -ne 1 ]]; then
        fail "git grep error (exit ${rc}) while scanning ${label} in ${scope}: ${output}"
    fi
}

echo "▶ Scanning tracked worktree & staged index..."
check_path_list "tracked worktree" < <(git -c core.quotepath=false ls-files)
check_path_list "staged index" < <(git -c core.quotepath=false diff --cached --name-only --diff-filter=ACMR)

# Exclude this script itself when scanning for the literal regex definitions
PATHSPEC_WORKTREE=(-- . ':!scripts/pre-push-privacy-check.sh')

git_grep_must_be_empty "worktree" "Potential secret/token" "$SECRET_PATTERN" "${PATHSPEC_WORKTREE[@]}"
git_grep_must_be_empty "staged index" "Potential secret/token" "$SECRET_PATTERN" --cached "${PATHSPEC_WORKTREE[@]}"

# Exclude synthetic unit tests under Tests/ that legitimately assert macOS path parsing
PATHSPEC_LOCAL_PATH=(-- . ':!scripts/pre-push-privacy-check.sh' ':!Tests/')
git_grep_must_be_empty "worktree (non-test)" "Machine-local /Users/ path" "$LOCAL_PATH_PATTERN" "${PATHSPEC_LOCAL_PATH[@]}"
git_grep_must_be_empty "staged index (non-test)" "Machine-local /Users/ path" "$LOCAL_PATH_PATTERN" --cached "${PATHSPEC_LOCAL_PATH[@]}"

# Also scan Tests/ specifically for the current user's home username to ensure no real host path leaks
CURRENT_USER="$(id -un)"
if [[ -n "$CURRENT_USER" ]]; then
    HOST_PATH_PATTERN="/Users/${CURRENT_USER}/"
    git_grep_must_be_empty "worktree (all files)" "Host username path (${HOST_PATH_PATTERN})" "$HOST_PATH_PATTERN" -- . ':!scripts/pre-push-privacy-check.sh'
    git_grep_must_be_empty "staged index (all files)" "Host username path (${HOST_PATH_PATTERN})" "$HOST_PATH_PATTERN" --cached -- . ':!scripts/pre-push-privacy-check.sh'
fi

# Collect commits to inspect (default: HEAD only; pass rev/range args to scan a commit range)
REVS=()
if [[ "$#" -gt 0 ]]; then
    for arg in "$@"; do
        while IFS= read -r sha; do
            [[ -n "$sha" ]] && REVS+=("$sha")
        done < <(git rev-list "$arg")
    done
else
    while IFS= read -r sha; do
        [[ -n "$sha" ]] && REVS+=("$sha")
    done < <(git rev-list -n 1 HEAD)
fi

SCANNED_COMMITS=0
if (( ${#REVS[@]} > 0 )); then
    echo "▶ Scanning ${#REVS[@]} commit(s)..."
    for sha in "${REVS[@]}"; do
        SCANNED_COMMITS=$((SCANNED_COMMITS + 1))
        check_path_list "commit ${sha}" < <(git -c core.quotepath=false ls-tree -r --name-only "$sha")
        git_grep_must_be_empty "commit ${sha}" "Potential secret/token" "$SECRET_PATTERN" "$sha" -- . ':!scripts/pre-push-privacy-check.sh'
        git_grep_must_be_empty "commit ${sha} (non-test)" "Machine-local /Users/ path" "$LOCAL_PATH_PATTERN" "$sha" -- . ':!scripts/pre-push-privacy-check.sh' ':!Tests/'
        if [[ -n "$CURRENT_USER" ]]; then
            git_grep_must_be_empty "commit ${sha} (all files)" "Host username path" "/Users/${CURRENT_USER}/" "$sha" -- . ':!scripts/pre-push-privacy-check.sh'
        fi
    done
fi

TRACKED_COUNT="$(git ls-files | wc -l | tr -d ' ')"

if [[ "$FAILURES" -gt 0 ]]; then
    echo "❌ Privacy gate failed with ${FAILURES} issue(s)." >&2
    exit 1
fi

echo "✅ Privacy gate passed (tracked-files=${TRACKED_COUNT}, scanned-commits=${SCANNED_COMMITS})."
