#!/bin/bash
# MacSettingOverrider release: build, zip, sign the update, add an appcast item.
#
#   scripts/release.sh                          build and sign only; changes nothing
#   scripts/release.sh --publish --notes FILE   also create the GitHub release and
#                                               push the appcast commit
#
# The version and build number come from Info.plist; raise both before a release.
# The Sparkle private key is read from KEYS_DIR. Installed copies only accept
# updates signed with it, so losing it ends automatic updates for them.
set -euo pipefail
cd "$(dirname "$0")/.."

REPO="bsiku3622/MacSettingOverrider"
APP="MacSettingOverrider.app"
ZIP_NAME="MacSettingOverrider.zip"
KEYS_DIR="${KEYS_DIR:-$HOME/Personal/MacSettingOverrider Keys}"
KEY="$KEYS_DIR/sparkle_ed25519_private.key"
SIGN_UPDATE=".build/artifacts/sparkle/Sparkle/bin/sign_update"
MARKER="<!-- APPCAST-ITEMS -->"

die() { echo "error: $*" >&2; exit 1; }
plist() { /usr/libexec/PlistBuddy -c "Print :$1" Info.plist; }

PUBLISH=0 NOTES=""
while [ $# -gt 0 ]; do
  case "$1" in
    --publish) PUBLISH=1 ;;
    --notes) shift; NOTES="${1:-}" ;;
    *) die "unknown option: $1" ;;
  esac
  shift
done

VERSION="$(plist CFBundleShortVersionString)"
BUILD="$(plist CFBundleVersion)"
TAG="v$VERSION"

[ -f "$KEY" ] || die "missing $KEY"
[ "$(plist SUPublicEDKey)" = "$(tr -d '[:space:]' < "$KEYS_DIR/sparkle_ed25519_public.txt")" ] \
  || die "SUPublicEDKey in Info.plist does not match the key on disk"
security find-identity -p codesigning | grep -q "DiskLens Self-Signed" || die "signing identity not found"
LAST="$(sed -n 's|.*<sparkle:version>\([0-9]*\)</sparkle:version>.*|\1|p' appcast.xml | sort -n | tail -1)"
[ "$BUILD" -gt "${LAST:-0}" ] || die "build $BUILD is not above $LAST, the last one in appcast.xml"

if [ "$PUBLISH" -eq 1 ]; then
  [ -f "$NOTES" ] || die "--publish needs --notes FILE"
  [ "$(git branch --show-current)" = main ] || die "publish from main; installed copies read its appcast.xml"
  [ -z "$(git status --porcelain)" ] || die "working tree is not clean"
  git fetch -q origin
  [ "$(git rev-parse HEAD)" = "$(git rev-parse origin/main)" ] || die "main and origin/main differ; push first"
  if gh release view "$TAG" --repo "$REPO" >/dev/null 2>&1; then die "release $TAG already exists"; fi
fi

./build.sh release

OUT=".build/release-artifacts/$VERSION"
rm -rf "$OUT"
mkdir -p "$OUT"
ZIP="$OUT/$ZIP_NAME"
ditto -c -k --sequesterRsrc --keepParent "$APP" "$ZIP"

SIGNATURE="$("$SIGN_UPDATE" --ed-key-file "$KEY" -p "$ZIP")"
"$SIGN_UPDATE" --ed-key-file "$KEY" --verify "$ZIP" "$SIGNATURE"

cat > "$OUT/item.xml" <<ITEM
        <item>
            <title>$VERSION</title>
            <pubDate>$(LC_ALL=C date -u '+%a, %d %b %Y %H:%M:%S +0000')</pubDate>
            <sparkle:version>$BUILD</sparkle:version>
            <sparkle:shortVersionString>$VERSION</sparkle:shortVersionString>
            <sparkle:minimumSystemVersion>$(plist LSMinimumSystemVersion)</sparkle:minimumSystemVersion>
            <sparkle:releaseNotesLink>https://github.com/$REPO/releases/tag/$TAG</sparkle:releaseNotesLink>
            <enclosure url="https://github.com/$REPO/releases/download/$TAG/$ZIP_NAME" length="$(stat -f%z "$ZIP")" type="application/octet-stream" sparkle:edSignature="$SIGNATURE"/>
        </item>
ITEM
grep -qF "$MARKER" appcast.xml || die "appcast.xml has no '$MARKER' line"
sed "/$MARKER/r $OUT/item.xml" appcast.xml > "$OUT/appcast.xml"
xmllint --noout "$OUT/appcast.xml"

if [ "$PUBLISH" -eq 0 ]; then
  echo "Built $ZIP and $OUT/appcast.xml. Nothing was published."
  exit 0
fi

# The release goes first, so the appcast never points at a missing download.
gh release create "$TAG" "$ZIP" --repo "$REPO" --title "MacSettingOverrider $VERSION" \
  --notes-file "$NOTES" --target "$(git rev-parse HEAD)"
cp "$OUT/appcast.xml" appcast.xml
git add appcast.xml
git commit -q -m "chore: add appcast item for $TAG"
git push origin main
echo "Released $TAG"
