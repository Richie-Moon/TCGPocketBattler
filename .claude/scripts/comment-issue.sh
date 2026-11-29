#!/usr/bin/env bash
#
# comment-issue.sh - Post a comment to a GitHub issue and print the result as JSON.
#
# Usage:   comment-issue.sh <issue-number> < body.md
# Example: comment-issue.sh 42 <<'EOF'        (a leading '#' is also accepted: '#42')
#          Markdown comment body. Quote 'EOF' so $vars and `code` stay literal.
#          EOF
#
# The body is read from stdin only, so Markdown never needs shell escaping.
#
# Designed for non-interactive / headless use (e.g. called from an AI skill):
#   - Never prompts. Success: one JSON object on stdout, exit 0.
#   - Failure: {"error": "...", "code": "..."} on stderr, non-zero exit:
#       2 = bad usage / invalid issue number / empty or over-long body
#       3 = issue not found (or token has no access to it)
#       4 = the number is a pull request, not an issue
#       5 = missing dependency (curl / jq), or token missing / rejected
#       6 = outcome unknown: the comment MAY have been posted. Do not blindly
#           re-run; check the issue first (view-issue.sh) to avoid duplicates
#       1 = any other GitHub/API error (incl. rate limiting, locked issue)
#     Except for 6, a failure means nothing was posted.
#
# Requirements: bash, curl, jq.
#
# Authentication: a token read from the environment variable named in TOKEN_VAR.
# It needs write access to issues on REPO (fine-grained PAT: "Issues: Read and
# write"; classic PAT: "repo"; GitHub Actions token: `permissions: issues: write`).

set -euo pipefail

# Same configuration as view-issue.sh: the only repository this script will post to.
# GitHub Actions sets GITHUB_REPOSITORY and GITHUB_API_URL automatically.
REPO="${GITHUB_REPOSITORY:-Richie-Moon/TCGPocketBattler}"
API_URL="${GITHUB_API_URL:-https://api.github.com}"
# Name of the environment variable that holds the token.
TOKEN_VAR="CUSTOM_GITHUB_PAT"
# GitHub's limit on comment length, in characters.
MAX_BODY=65536

# Emit a JSON error on stderr and exit. Uses printf so it works even without jq.
fail() {
  local code="$1" exit_code="$2" msg="$3"
  msg=${msg//\\/\\\\}; msg=${msg//\"/\\\"}
  msg=${msg//$'\n'/ }; msg=${msg//$'\r'/}; msg=${msg//$'\t'/ }
  printf '{"error":"%s","code":"%s"}\n' "$msg" "$code" >&2
  exit "$exit_code"
}

# ---------------------------------------------------------------------------
# Validate input and environment
# ---------------------------------------------------------------------------
[[ $# -eq 1 ]] || fail usage 2 "Expected exactly one argument: the issue number, with the comment on stdin. Usage: $(basename "$0") <issue-number> < body.md"

ISSUE="${1#\#}"
[[ "$ISSUE" =~ ^[1-9][0-9]{0,9}$ ]] || fail invalid_issue_number 2 "Invalid issue number: '$1'. Must be a positive integer."

# Without this, an interactive call would hang waiting for input.
[[ ! -t 0 ]] || fail usage 2 "No comment body: pipe or redirect it to stdin."

command -v curl >/dev/null 2>&1 || fail missing_dependency 5 "'curl' is not installed or not on PATH."
command -v jq   >/dev/null 2>&1 || fail missing_dependency 5 "'jq' is not installed or not on PATH."

TOKEN="${!TOKEN_VAR:-}"
[[ -n "$TOKEN" ]] || fail missing_token 5 "Environment variable $TOKEN_VAR is not set or empty."

WORK_DIR="$(mktemp -d)"
trap 'rm -rf "$WORK_DIR"' EXIT

# Headers go in a private temp file so the token never appears on a command line
# (and therefore not in `ps` output or shell traces).
HEADERS="$WORK_DIR/headers"
( umask 077; printf 'Authorization: Bearer %s\nAccept: application/vnd.github+json\nContent-Type: application/json\nX-GitHub-Api-Version: 2022-11-28\nUser-Agent: comment-issue-script\n' "$TOKEN" >"$HEADERS" )

PAYLOAD="$WORK_DIR/payload"
RESPONSE="$WORK_DIR/response"

jq -Rs '{body: .}' >"$PAYLOAD" || fail invalid_body 2 "Could not read the comment body from stdin."
# jq -e reports through its exit status, so CRLF output from Windows jq can't matter.
jq -e '.body | test("\\S")' "$PAYLOAD" >/dev/null || fail empty_body 2 "Comment body on stdin is empty."
jq -e --argjson max "$MAX_BODY" '.body | length <= $max' "$PAYLOAD" >/dev/null \
  || fail body_too_long 2 "Comment body is longer than $MAX_BODY characters."

# Exit for a non-success HTTP status; the response is in $RESPONSE.
fail_status() {
  local status="$1" msg
  case "$status" in
    401) fail unauthorized 5 "Token in $TOKEN_VAR was rejected (HTTP 401)." ;;
    404|410) fail not_found 3 "Issue #$ISSUE not found in $REPO (or token has no access)." ;;
    *)
      msg="$(jq -r '.message // empty' "$RESPONSE" 2>/dev/null || true)"
      fail api_error 1 "GitHub API returned HTTP $status for issue #$ISSUE${msg:+: $msg}" ;;
  esac
}

# ---------------------------------------------------------------------------
# Check the target: the comments endpoint accepts pull requests too
# ---------------------------------------------------------------------------
ISSUE_PATH="repos/$REPO/issues/$ISSUE"

STATUS="$(curl -sS --max-time 30 --retry 2 -H @"$HEADERS" -o "$RESPONSE" -w '%{http_code}' \
            "$API_URL/$ISSUE_PATH" 2>"$WORK_DIR/curl_err")" \
  || fail network_error 1 "Request to $API_URL failed: $(cat "$WORK_DIR/curl_err")"
[[ "$STATUS" == 200 ]] || fail_status "$STATUS"

if jq -e 'has("pull_request")' "$RESPONSE" >/dev/null; then
  fail is_pull_request 4 "#$ISSUE in $REPO is a pull request, not an issue."
fi

# ---------------------------------------------------------------------------
# Post. Not idempotent, so never retried: a lost response may hide a success.
# ---------------------------------------------------------------------------
rc=0
STATUS="$(curl -sS --max-time 30 -H @"$HEADERS" -o "$RESPONSE" -w '%{http_code}' \
            --data-binary @"$PAYLOAD" "$API_URL/$ISSUE_PATH/comments" 2>"$WORK_DIR/curl_err")" || rc=$?
case "$rc" in
  0) ;;
  # 6 = DNS, 7 = connect: the request never left, so nothing was posted.
  6|7) fail network_error 1 "Request to $API_URL failed: $(cat "$WORK_DIR/curl_err")" ;;
  *) fail outcome_unknown 6 "Comment on #$ISSUE may or may not have been posted: $(cat "$WORK_DIR/curl_err")" ;;
esac

case "$STATUS" in
  201) ;;
  5??) fail outcome_unknown 6 "Comment on #$ISSUE may or may not have been posted: GitHub API returned HTTP $STATUS." ;;
  *) fail_status "$STATUS" ;;
esac

jq --arg repo "$REPO" --argjson number "$ISSUE" '{
    repo: $repo,
    number: $number,
    comment: {
      id,
      author: (.user.login // "ghost"),
      created_at,
      url: .html_url,
      body
    }
  }' "$RESPONSE" || fail outcome_unknown 6 "Comment on #$ISSUE was accepted (HTTP 201), but the response could not be read."
