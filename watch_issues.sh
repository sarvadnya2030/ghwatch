#!/usr/bin/env bash
# Lists new, plausibly free issues across the curated + auto-discovered AI repos. Read-only: never comments or assigns.
# Any new issue from repos.txt and repos_auto.txt that we can plausibly do on our hardware (skip.regex).
# New hits go to NEW_ISSUES.md (newest first, labeled issues starred) and a desktop notification. Each is reported once.
set -u
export DIR="$(cd "$(dirname "$0")" && pwd)"
exec 9>"$DIR/.lock"; flock -n 9 || exit 0   # one scan at a time
export GH_TOKEN="${GH_TOKEN:-$(gh auth token -u sarvadnya2030 2>/dev/null)}"
export SKIP_HW; SKIP_HW=$(<"$DIR/skip.regex")   # hardware/OS we do not have (ours: Linux, CPU, A5000 16GB, 2070 8GB)
export SEEN="$DIR/seen.txt"; OUT="$DIR/NEW_ISSUES.md"; touch "$SEEN"
export SINCE=$(date -u -d '3 days ago' +%FT%TZ)
export FIX_OFFER='(?i)(i have a (fix|patch)|i can (open|submit|send|work|take)|i.?d (like|be happy|love) to|i would (like|love) to|happy to (send|open|submit|raise)|i.?ll (work|open|submit|take|send)|working on|take this|pick (this|it) up|fix (is )?(ready|public)|my (pr|fix|patch)|not ready for contributions|assigned to me|open a (pr|pull request)|could (open|submit|send)|looks reasonable)'
export LABELED='(?i)^(good[ -]first[ -]issue|help[ -]wanted|good first issue|contributions? welcome|up for grabs|beginner.*|first[ -]timers?[ -]only)$'
export TMP; TMP=$(mktemp -d); trap 'rm -rf "$TMP"' EXIT

check_repo() {  # $1 = owner/name, $2 = curated|auto
  local r=$1 key out
  out=$(gh api "repos/$r/issues?state=open&assignee=none&sort=created&direction=desc&per_page=30" </dev/null 2>/dev/null) || return 0
  jq -c --arg r "$r" --arg since "$SINCE" --arg rx "$FIX_OFFER" --arg lab "$LABELED" --arg hw "$SKIP_HW" '
    .[] | select(.pull_request|not) | select(.created_at >= $since) | select(.comments < 2)
    | select(.title|test("Dependency Dashboard")|not)
    | select(([.labels[].name]|map(test("(?i)^(question|duplicate|invalid|wontfix|blocked)$"))|any)|not)
    | select((.body // "")|test($rx)|not)
    | ([.labels[].name]|map(test($lab))|any) as $star
    | select(([.title]+[.labels[].name]|join(" "))|test($hw;"i")|not)
    | {r:$r,n:.number,t:.title,c:.comments,s:$star,d:.created_at[:10],l:([.labels[].name]|join(","))}' <<<"$out" |
  while read -r row; do
    local n; n=$(jq -r .n <<<"$row"); key="$r#$n"
    grep -qxF "$key" "$SEEN" && continue
    # a failed lookup (rate limit) leaves the issue unseen, so the next run retries it
    cm='[]'
    [ "$(jq -r .c <<<"$row")" != 0 ] && { cm=$(gh api "repos/$r/issues/$n/comments" </dev/null 2>/dev/null) || continue; }
    tl=$(gh api "repos/$r/issues/$n/timeline" </dev/null 2>/dev/null) || continue
    echo "$key" >> "$TMP/seen.new"
    jq -e --arg rx "$FIX_OFFER" 'map(.body//""|test($rx))|any' <<<"$cm" >/dev/null && continue
    jq -e '[.[]|select(.event=="cross-referenced" and .source.issue.pull_request and .source.issue.state=="open")]|length > 0' <<<"$tl" >/dev/null && continue
    echo "$row" >> "$TMP/hits.jsonl"
  done
}
export -f check_repo

{ grep -hv '^#' "$DIR/repos.txt" | grep . | sed 's/$/ curated/'
  [ -f "$DIR/repos_auto.txt" ] && grep -hxvFf <(grep -hv '^#' "$DIR/repos.txt") "$DIR/repos_auto.txt" | sed 's/$/ auto/'
} | { [ -n "${WATCH_REPOS:-}" ] && tr ' ' '\n' <<<"$WATCH_REPOS" | sed 's/$/ curated/' || cat; } |
  xargs -P 8 -L 1 bash -c 'check_repo "$0" "$1"'

[ -f "$TMP/seen.new" ] && sort -u "$TMP/seen.new" >> "$SEEN"
if [ -s "$TMP/hits.jsonl" ]; then
  sort -t'"' -k1,1 "$TMP/hits.jsonl" | jq -s -c 'sort_by(.s|not)|.[]' > "$TMP/sorted.jsonl"
  { echo "## $(date '+%F %H:%M')"
    jq -r '"- \(if .s then "★ " else "" end)[\(.r)#\(.n)](https://github.com/\(.r)/issues/\(.n)) | \(.d) | \(.c)c | \(.l) | \(.t[:90])"' "$TMP/sorted.jsonl"
    echo; cat "$OUT" 2>/dev/null || true; } > "$OUT.new" && mv "$OUT.new" "$OUT"
  count=$(wc -l < "$TMP/sorted.jsonl")
  DBUS_SESSION_BUS_ADDRESS=unix:path=/run/user/$(id -u)/bus notify-send "New open AI issues: $count" \
    "$(jq -r '"\(if .s then "★" else "" end)\(.r)#\(.n) \(.t[:45])"' "$TMP/sorted.jsonl" | head -4)" 2>/dev/null
fi
