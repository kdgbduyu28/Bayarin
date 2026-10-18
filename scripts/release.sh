#!/usr/bin/env bash
#
# Build Bayarin for the web and deploy it to Cloudflare Pages.
#
#   ./scripts/release.sh               # build + deploy
#   ./scripts/release.sh --no-deploy   # build only, into build/web
#
# Same Cloudflare account and flow as gawain/scripts/release.sh.
# Always a production deploy, whatever git branch you are on.

set -euo pipefail

PROJECT=bayarin
WRANGLER=(npx --yes wrangler@4)
# Stops wrangler from pausing on a hidden metrics prompt.
export WRANGLER_SEND_METRICS=false

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
DEPLOY=true

for arg in "$@"; do
  case "$arg" in
    --no-deploy) DEPLOY=false ;;
    -h|--help)   sed -n '3,9p' "$0"; exit 0 ;;
    *) echo "release.sh: unknown option '$arg'" >&2; exit 2 ;;
  esac
done

if [[ "$DEPLOY" == true ]]; then
  echo "==> checking Cloudflare login"
  if ! whoami_out="$("${WRANGLER[@]}" whoami </dev/null 2>&1)" \
      || ! grep -qi "you are logged in" <<<"$whoami_out"; then
    echo "$whoami_out" >&2
    echo "release.sh: not signed in. Run: npx wrangler@4 login   (or pass --no-deploy)" >&2
    exit 1
  fi
  grep -i "you are logged in" <<<"$whoami_out" | sed 's/^/    /' || true
fi

echo "==> testing"
cd "$ROOT"
flutter analyze --no-pub
flutter test --no-pub

echo "==> building"
# --no-web-resources-cdn serves CanvasKit from the site itself instead of
# gstatic.com, so the app still opens offline once the service worker has it.
flutter build web --release --no-web-resources-cdn

# Keep the service worker and entry files fresh so a deploy reaches people on
# their next visit instead of waiting on the browser cache.
cat > build/web/_headers <<'EOF'
/flutter_service_worker.js
  Cache-Control: no-cache
/index.html
  Cache-Control: no-cache
/flutter_bootstrap.js
  Cache-Control: no-cache
/version.json
  Cache-Control: no-cache
EOF

if [[ "$DEPLOY" == false ]]; then
  echo "Built: $ROOT/build/web ($(du -sh build/web | cut -f1)), not deployed"
  exit 0
fi

# Create the Pages project on first deploy; later runs skip this.
if ! "${WRANGLER[@]}" pages project list </dev/null 2>/dev/null | grep -q "│ ${PROJECT} "; then
  echo "==> creating Pages project ${PROJECT}"
  "${WRANGLER[@]}" pages project create "$PROJECT" --production-branch main --force </dev/null
fi

echo "==> deploying to Cloudflare Pages project ${PROJECT}"
"${WRANGLER[@]}" pages deploy build/web --project-name "$PROJECT" --branch main --commit-dirty=true </dev/null

# bayarin.pages.dev is already taken, so Cloudflare gives the project its own
# subdomain. Print whatever it really is.
domain="$("${WRANGLER[@]}" pages project list </dev/null 2>/dev/null | awk -F'│' -v p="$PROJECT" '{gsub(/ /,"",$2)} $2==p {gsub(/ /,"",$3); print $3}')"
echo ""
echo "Live: https://${domain:-${PROJECT}.pages.dev}"
