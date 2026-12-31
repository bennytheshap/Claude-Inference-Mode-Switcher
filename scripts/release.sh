#!/bin/bash
# Tests, builds, signs, notarizes and publishes a GitHub release.
# Usage: scripts/release.sh <version> [--dry-run]
# See "Cutting a release" in README.md.
set -euo pipefail

NAME=ClaudeDeploymentModeSwitcher
NOTARY_TIMEOUT=1800 # seconds
NOTARY_INTERVAL=20

usage() {
    echo "Usage: scripts/release.sh <version> [--dry-run]    e.g. scripts/release.sh 1.0"
}
step() { printf '\n==> %s\n' "$*"; }
die() { printf '\nerror: %s\n' "$*" >&2; exit 1; }
# A problem with the repo's state: fatal for a release, a warning in a dry run.
problem() {
    if $DRY_RUN; then echo "warning: $*" >&2; else die "$*"; fi
}
show_log() {
    grep -E 'error:|failed|FAILED' "$1" | tail -n 20 >&2 || tail -n 20 "$1" >&2
    echo "Full log: $1" >&2
}

DRY_RUN=false
VERSION=
for arg in "$@"; do
    case "$arg" in
        --dry-run) DRY_RUN=true ;;
        -h | --help) usage; exit 0 ;;
        -*) usage >&2; die "unknown option: $arg" ;;
        *) [[ -z $VERSION ]] || { usage >&2; die "more than one version given"; }
           VERSION=$arg ;;
    esac
done
[[ -n $VERSION ]] || { usage >&2; exit 1; }
VERSION=${VERSION#v} # v1.0 and 1.0 mean the same release
[[ $VERSION =~ ^(0|[1-9][0-9]*)(\.(0|[1-9][0-9]*)){1,2}$ ]] ||
    die "version must look like 1.2 or 1.2.3 (got '$VERSION')"
TAG=v$VERSION

cd "$(dirname "$0")/.."

step "Checking the repository"
for tool in git gh xcodebuild; do
    command -v "$tool" >/dev/null || die "$tool is not installed"
done
gh auth status >/dev/null 2>&1 || die "gh is not logged in; run: gh auth login"
# Ask GitHub for the current name, since origin may point at an old one.
REPO_INFO=$(gh repo view "$(git remote get-url origin)" --json nameWithOwner,viewerPermission \
    --jq '.nameWithOwner + " " + .viewerPermission') || die "can't read the GitHub repository"
REPO=${REPO_INFO% *}
case "${REPO_INFO##* }" in
    ADMIN | MAINTAIN | WRITE) ;;
    *) die "your gh login can't publish releases to $REPO" ;;
esac

COMMIT=$(git rev-parse HEAD)
BUILD=$(git rev-list --count HEAD)
BRANCH=$(git rev-parse --abbrev-ref HEAD)
REMOTE_MAIN=$(git ls-remote origin refs/heads/main | cut -f1) || die "can't reach origin"
REMOTE_TAG=$(git ls-remote origin "refs/tags/$TAG") || die "can't reach origin"
# Unlike "gh release view", this also lists drafts and fails on network errors.
RELEASES=$(gh api --paginate "repos/$REPO/releases" --jq '.[].tag_name') ||
    die "can't list the existing releases"

[[ -z $(git status --porcelain) ]] || problem "there are uncommitted changes; they would not be in the build"
[[ $BRANCH == main ]] || problem "releases are cut from main, not $BRANCH"
[[ $COMMIT == "$REMOTE_MAIN" ]] || problem "HEAD doesn't match main on GitHub; push or pull first"
[[ -z $REMOTE_TAG ]] || problem "tag $TAG already exists on GitHub"
[[ -z $(git tag --list "$TAG") ]] || problem "tag $TAG already exists locally"
[[ $'\n'"$RELEASES"$'\n' != *$'\n'"$TAG"$'\n'* ]] || problem "release $TAG already exists (possibly as a draft)"

TEMP=${TMPDIR:-/tmp}
WORK=$(mktemp -d "${TEMP%/}/$NAME-release.XXXXXX")
ARCHIVE=$WORK/$NAME.xcarchive
echo "$REPO $TAG (build $BUILD) from ${COMMIT:0:7}"
echo "Working in $WORK"

# Build an export of the commit, so the app matches the tag exactly.
mkdir "$WORK/source"
git archive "$COMMIT" | tar -x -C "$WORK/source"

step "Running the tests and building the app"
xcodebuild test -project "$WORK/source/$NAME.xcodeproj" -scheme "$NAME" \
    -destination "platform=macOS,arch=$(uname -m)" -derivedDataPath "$WORK/test-data" \
    >"$WORK/test.log" 2>&1 &
TEST_PID=$!
xcodebuild archive -project "$WORK/source/$NAME.xcodeproj" -scheme "$NAME" \
    -destination 'generic/platform=macOS' -derivedDataPath "$WORK/build-data" \
    -archivePath "$ARCHIVE" MARKETING_VERSION="$VERSION" CURRENT_PROJECT_VERSION="$BUILD" \
    >"$WORK/build.log" 2>&1 &
BUILD_PID=$!
trap 'kill $TEST_PID $BUILD_PID 2>/dev/null || true' EXIT
TEST_OK=true BUILD_OK=true
wait $TEST_PID || TEST_OK=false
wait $BUILD_PID || BUILD_OK=false
trap - EXIT
$TEST_OK || show_log "$WORK/test.log"
$BUILD_OK || show_log "$WORK/build.log"
$TEST_OK || die "the tests failed"
$BUILD_OK || die "the build failed"
grep -E 'Executed [0-9]+ tests?' "$WORK/test.log" | tail -n 1 || die "no tests were run"

if $DRY_RUN; then
    step "Skipping Developer ID signing and notarization (dry run)"
    APP=$ARCHIVE/Products/Applications/$NAME.app
    ZIP=$WORK/$NAME-$VERSION-dry-run.zip
else
    step "Signing with Developer ID and uploading to Apple for notarization"
    cat >"$WORK/export.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
	<key>method</key><string>developer-id</string>
	<key>destination</key><string>upload</string>
	<key>signingStyle</key><string>automatic</string>
</dict>
</plist>
PLIST
    xcodebuild -exportArchive -archivePath "$ARCHIVE" -exportPath "$WORK/upload" \
        -exportOptionsPlist "$WORK/export.plist" -allowProvisioningUpdates \
        >"$WORK/upload.log" 2>&1 || { show_log "$WORK/upload.log"; die "signing or uploading failed"; }

    step "Waiting for Apple to notarize the app (up to $((NOTARY_TIMEOUT / 60)) minutes)"
    SECONDS=0
    until xcodebuild -exportNotarizedApp -archivePath "$ARCHIVE" -exportPath "$WORK/notarized" \
        >"$WORK/notarize.log" 2>&1; do
        if ((SECONDS >= NOTARY_TIMEOUT)); then
            show_log "$WORK/notarize.log"
            die "no notarized app after $((NOTARY_TIMEOUT / 60)) minutes"
        fi
        echo "Not ready after ${SECONDS}s"
        sleep "$NOTARY_INTERVAL"
    done
    APP=$WORK/notarized/$NAME.app
    ZIP=$WORK/$NAME-$VERSION.zip
fi

step "Packaging and checking the app"
ditto -c -k --sequesterRsrc --keepParent "$APP" "$ZIP"
# Check a copy unpacked from the zip: that is what people will run.
mkdir "$WORK/unpacked"
ditto -x -k "$ZIP" "$WORK/unpacked"
APP=$WORK/unpacked/$NAME.app
plist() { plutil -extract "$1" raw -o - "$APP/Contents/Info.plist"; }
[[ $(plist CFBundleShortVersionString) == "$VERSION" ]] || die "the app has the wrong version"
[[ $(plist CFBundleVersion) == "$BUILD" ]] || die "the app has the wrong build number"
ARCHS=" $(lipo -archs "$APP/Contents/MacOS/$NAME") "
[[ $ARCHS == *" arm64 "* && $ARCHS == *" x86_64 "* ]] || die "the app isn't universal (found:$ARCHS)"
codesign --verify --deep --strict "$APP" || die "the signature is not valid"
SIGNATURE=$(codesign -dvv "$APP" 2>&1)
[[ $SIGNATURE == *"(runtime)"* ]] || die "the hardened runtime is off"
if ! $DRY_RUN; then
    TEAM=$(plutil -extract ApplicationProperties.Team raw -o - "$ARCHIVE/Info.plist")
    [[ $SIGNATURE == *"Authority=Developer ID Application: "* ]] || die "the app isn't signed with Developer ID"
    [[ $SIGNATURE == *"TeamIdentifier=$TEAM"* ]] || die "the app is signed by the wrong team"
    xcrun stapler validate -q "$APP" || die "the notarization ticket isn't attached"
    VERDICT=$(spctl --assess --type execute -vv "$APP" 2>&1) || die "Gatekeeper rejects the app: $VERDICT"
    [[ $VERDICT == *"source=Notarized Developer ID"* ]] || die "Gatekeeper doesn't see a notarized app: $VERDICT"
fi
echo "Version $VERSION (build $BUILD), universal, signature valid"

if $DRY_RUN; then
    step "Dry run finished; nothing was uploaded or published"
    echo "$ZIP"
    exit 0
fi

step "Ready to publish"
echo "Repository: https://github.com/$REPO"
echo "Release:    $TAG at ${COMMIT:0:7}"
echo "File:       $ZIP"
ANSWER=
read -r -p "Type $VERSION to publish it, or anything else to stop: " ANSWER || true
[[ $ANSWER == "$TAG" || $ANSWER == "$VERSION" ]] || die "not published"

gh release create "$TAG" "$ZIP" --repo "$REPO" --target "$COMMIT" --title "$TAG" --generate-notes ||
    die "publishing failed; check https://github.com/$REPO/releases for a leftover draft before retrying"
