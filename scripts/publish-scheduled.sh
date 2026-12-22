#!/usr/bin/env bash
# Publish scheduled Sulfa Law blog posts whose date has arrived.
# Reads scheduled/manifest.tsv: <YYYY-MM-DD>\t<slug>
set -euo pipefail
SITE_DIR="$(cd "$(dirname "$0")/.." && pwd)"
cd "$SITE_DIR"
MANIFEST="scheduled/manifest.tsv"; LOG="scheduled/publish.log"
TODAY="${TODAY:-$(date +%F)}"
log() { echo "[$(date '+%F %T')] $*" | tee -a "$LOG"; }
[ -f "$MANIFEST" ] || { echo "no manifest"; exit 0; }

DUE=()
while IFS=$'\t' read -r pubdate slug; do
  [ -z "${pubdate:-}" ] && continue
  [[ "$pubdate" == \#* ]] && continue
  [[ "$pubdate" > "$TODAY" ]] && { log "skip $slug (due $pubdate)"; continue; }
  [ -f "scheduled/${pubdate}-${slug}.astro" ] || { log "warn: $slug due $pubdate but staged file missing"; continue; }
  DUE+=("$pubdate|$slug")
done < "$MANIFEST"
[ ${#DUE[@]} -eq 0 ] && { log "nothing due on $TODAY"; exit 0; }

export CLOUDFLARE_API_TOKEN="$(cat /data/.config/OpenBot/agent-api-keys/.vault/agent-2f2adc12-45f0-4060-b976-1d9554618cb3/CLOUDFLARE_API_TOKEN)"
export CLOUDFLARE_ACCOUNT_ID="$(cat /data/.config/OpenBot/agent-api-keys/.vault/agent-2f2adc12-45f0-4060-b976-1d9554618cb3/CLOUDFLARE_ACCOUNT_ID)"
set -a; . /work/.env; set +a

for item in "${DUE[@]}"; do
  pubdate="${item%%|*}"; slug="${item#*|}"
  SRC="scheduled/${pubdate}-${slug}.astro"; DEST="src/pages/blog/${slug}.astro"
  if [ -f "$DEST" ]; then log "already published: $slug"; mv "$SRC" "scheduled/published-$(basename "$SRC")"; continue; fi
  log "publishing $slug ($pubdate)"
  mv "$SRC" "$DEST"
done

git add -A
git commit -m "chore: publish scheduled posts for $TODAY [agent]" || log "nothing to commit"
git push "https://x-access-token:${GITHUB_TOKEN}@github.com/team229/sulfablaw.git" main
npm run build
npm run deploy
for item in "${DUE[@]}"; do
  pubdate="${item%%|*}"; slug="${item#*|}"
  log "live check $slug: $(curl -s -o /dev/null -w '%{http_code}' "https://www.sulfablaw.com/blog/${slug}/")"
done
grep -v -F -f <(for i in "${DUE[@]}"; do printf '%s\t%s\n' "${i%%|*}" "${i#*|}"; done) "$MANIFEST" > "${MANIFEST}.tmp" || true
mv "${MANIFEST}.tmp" "$MANIFEST"
log "done: ${#DUE[@]} post(s) published on $TODAY"
