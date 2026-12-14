#!/usr/bin/env bash
# Posts a Terraform plan to a pull request as one comment per stack, and updates that comment on
# every later run instead of adding a new one. Finds its own comment by a hidden marker.
#
# Usage: scripts/plan-comment.sh <stack-dir> <status> <plan-text-file|->
#   status: planned | failed | skipped
#   Needs GH_TOKEN (pull-requests: write), GITHUB_REPOSITORY and PR_NUMBER; GITHUB_SERVER_URL,
#   GITHUB_RUN_ID are used for the run link when set. Uses the gh CLI and jq.
#
# The comment is public once the repo is: AWS account IDs (12 digits) and GUIDs (Azure subscription,
# tenant and client IDs) are replaced with placeholders before posting. The full plan stays in the
# workflow log, where GitHub masks the account ID.
set -euo pipefail

if [ "$#" -ne 3 ]; then
  echo "usage: $0 <stack-dir> <planned|failed|skipped> <plan-text-file|->" >&2
  exit 2
fi

stack="$1"
status="$2"
plan_file="$3"
: "${GITHUB_REPOSITORY:?}" "${PR_NUMBER:?}"

marker="<!-- terraform-plan: ${stack} -->"
max_chars=60000 # GitHub comments hold 65,536 characters; leave room for the rest of the body.

plan=""
if [ "$plan_file" != "-" ]; then
  plan="$(sed -E \
    -e 's/[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}/<redacted-id>/g' \
    -e 's/(^|[^0-9])[0-9]{12}([^0-9]|$)/\1<account-id>\2/g' \
    "$plan_file")"
fi

summary="$(grep -E '^(Plan:|No changes\.|Changes to Outputs:)' <<<"$plan" | head -n 1 || true)"
if [ "${#plan}" -gt "$max_chars" ]; then
  plan="${plan:0:$max_chars}"$'\n\n... (truncated; the full plan is in the workflow log)'
fi

run_link=""
if [ -n "${GITHUB_RUN_ID:-}" ]; then
  run_link=" ([workflow run](${GITHUB_SERVER_URL:-https://github.com}/${GITHUB_REPOSITORY}/actions/runs/${GITHUB_RUN_ID}))"
fi

case "$status" in
  planned) headline="**Terraform plan for \`${stack}\`**${run_link}: ${summary:-see below}" ;;
  failed) headline="**Terraform plan for \`${stack}\` failed**${run_link}. The error is below." ;;
  skipped) headline="**Terraform plan for \`${stack}\` skipped**: no live sandbox (\`SANDBOX_EXPIRES\` has passed or isn't set, or \`TF_STATE_BUCKET\` isn't set). Run \`sandboxctl apply bucket oidc\` and push again to plan." ;;
  *)
    echo "status must be planned, failed or skipped" >&2
    exit 2
    ;;
esac

body="${marker}
${headline}"
if [ -n "$plan" ]; then
  body="${body}

<details><summary>Show plan</summary>

\`\`\`
${plan}
\`\`\`

</details>"
fi

# Find this stack's earlier comment, a page at a time.
comment_id=""
page=1
while :; do
  ids="$(gh api "repos/${GITHUB_REPOSITORY}/issues/${PR_NUMBER}/comments?per_page=100&page=${page}" \
    --jq ".[] | select(.body | startswith(\"${marker}\")) | .id")"
  if [ -n "$ids" ]; then
    comment_id="$(head -n 1 <<<"$ids")"
    break
  fi
  count="$(gh api "repos/${GITHUB_REPOSITORY}/issues/${PR_NUMBER}/comments?per_page=100&page=${page}" --jq 'length')"
  [ "$count" -lt 100 ] && break
  page=$((page + 1))
done

if [ -n "$comment_id" ]; then
  gh api -X PATCH "repos/${GITHUB_REPOSITORY}/issues/comments/${comment_id}" -f body="$body" >/dev/null
  echo "Updated plan comment ${comment_id} for ${stack}."
else
  gh api -X POST "repos/${GITHUB_REPOSITORY}/issues/${PR_NUMBER}/comments" -f body="$body" >/dev/null
  echo "Posted plan comment for ${stack}."
fi
