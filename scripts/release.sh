#!/usr/bin/env bash
#
# Build Bayarin for the web and deploy it to Cloudflare Pages.
#
#   ./scripts/release.sh               # build + deploy
#   ./scripts/release.sh --no-deploy   # build only, into build/web
#   ./scripts/release.sh --apk         # Android: tag + push; GitHub builds the APK into Releases
#   ./scripts/release.sh --apk=v1.2.0  # same, with an explicit version (default: pubspec.yaml)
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
APK=false
APK_TAG=

for arg in "$@"; do
  case "$arg" in
    --no-deploy) DEPLOY=false ;;
    --apk)       APK=true ;;
    --apk=*)     APK=true; APK_TAG="${arg#--apk=}" ;;
    -h|--help)   sed -n '3,11p' "$0"; exit 0 ;;
    *) echo "release.sh: unknown option '$arg'" >&2; exit 2 ;;
  esac
done

# --apk: tag this commit and push the tag. GitHub Actions
# (.github/workflows/android-release.yml) builds the APK from that tag and attaches it to
# the repository's Releases page, so nothing is built here and it costs nothing.
release_apk() {
  local tag="$1"
  cd "$ROOT"
  [[ -n "$tag" ]] || tag="v$(sed -n 's/^version: *\([^+]*\).*/\1/p' pubspec.yaml)"
  [[ "$tag" == v* ]] || tag="v$tag"
  if ! git remote get-url origin >/dev/null 2>&1; then
    echo "release.sh: no GitHub remote yet; create the repo and push it first" >&2
    exit 1
  fi
  if [[ -n "$(git status --porcelain --untracked-files=no)" ]]; then
    echo "release.sh: commit your changes first; the APK is built from GitHub, not this folder" >&2
    exit 1
  fi
  git fetch --quiet origin
  if ! git merge-base --is-ancestor HEAD '@{u}' 2>/dev/null; then
    echo "release.sh: push this branch first (git push); the APK is built from GitHub" >&2
    exit 1
  fi
  if git rev-parse --quiet --verify "refs/tags/$tag" >/dev/null \
      || git ls-remote --exit-code --tags origin "refs/tags/$tag" >/dev/null; then
    echo "release.sh: $tag already exists; bump the version or pass --apk=vX.Y.Z" >&2
    exit 1
  fi
  git tag -a "$tag" -m "$tag"
  git push --quiet origin "refs/tags/$tag"
  local repo
  repo="$(git remote get-url origin | sed -E 's#^(git@github\.com:|https://github\.com/)##; s#\.git$##')"
  echo "Tagged $tag; GitHub Actions is building the APK (15-25 min):"
  echo "  progress: https://github.com/$repo/actions/workflows/android-release.yml"
  echo "  download: https://github.com/$repo/releases/tag/$tag"
}

if [[ "$APK" == true ]]; then
  release_apk "$APK_TAG"
  exit 0
fi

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
