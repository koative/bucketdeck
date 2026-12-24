#!/bin/bash
set -euo pipefail

version=${1:-}
if [[ ! $version =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]]; then
  echo "Usage: scripts/package-release.sh MAJOR.MINOR.PATCH" >&2
  exit 2
fi

root=$(cd "$(dirname "$0")/.." && pwd)
# The Mac app comes first in project.yml; the iPhone app has a version of its own.
project_version=$(/usr/bin/awk '$1 == "MARKETING_VERSION:" { print $2; exit }' "$root/project.yml")
project_version=${project_version//\"/}
if [[ $project_version != "$version" ]]; then
  echo "project.yml has MARKETING_VERSION ${project_version:-<missing>}; set it to $version and regenerate the project first." >&2
  exit 1
fi

: "${BUCKETDECK_SIGNING_IDENTITY:?Set BUCKETDECK_SIGNING_IDENTITY to your Developer ID Application SHA-1 fingerprint}"
: "${BUCKETDECK_TEAM_ID:?Set BUCKETDECK_TEAM_ID to your Apple Developer team ID}"
: "${BUCKETDECK_NOTARY_PROFILE:?Set BUCKETDECK_NOTARY_PROFILE to a notarytool Keychain profile}"
: "${BUCKETDECK_UPDATE_KEY:?Set BUCKETDECK_UPDATE_KEY to the file with the private update signing key}"

if [[ ! -r $BUCKETDECK_UPDATE_KEY ]]; then
  echo "Cannot read the update signing key at $BUCKETDECK_UPDATE_KEY; without its signature no installed app takes the update." >&2
  exit 1
fi

notes="$root/docs/releases/v$version.md"
if [[ ! -f $notes ]]; then
  echo "Write the release notes first: $notes" >&2
  exit 1
fi

if [[ ! $BUCKETDECK_SIGNING_IDENTITY =~ ^[[:xdigit:]]{40}$ ]]; then
  echo "Set BUCKETDECK_SIGNING_IDENTITY to the 40-character SHA-1 fingerprint from security find-identity." >&2
  exit 1
fi

identity_record=$(/usr/bin/security find-identity -v -p codesigning | /usr/bin/grep -i "$BUCKETDECK_SIGNING_IDENTITY" || true)
if [[ $identity_record != *'"Developer ID Application:'* ]]; then
  echo "The selected fingerprint is not a valid Developer ID Application identity." >&2
  exit 1
fi

# The official app includes Pro, whose code is in a private repository checked out as Pro/.
if [[ ! -f $root/Pro/project.yml ]]; then
  echo "Check out the Pro repository into Pro/ first; a release without it would take Pro away from its buyers." >&2
  exit 1
fi

for repository in "$root" "$root/Pro"; do
  if [[ -n $(git -C "$repository" status --porcelain) ]]; then
    echo "Commit or discard local changes in $repository before packaging a release." >&2
    exit 1
  fi
done

xcodegen generate --quiet --spec "$root/Pro/project.yml" --project "$root/Pro"

# Apache 2.0 needs the bundled packages' licenses and notices in the app; the About window shows Credits.html.
/usr/bin/python3 "$root/scripts/generate-credits.py" --check

# The DMG keeps one name across releases, so releases/latest/download/Bucketdeck-macOS.dmg is a stable link.
distribution="$root/dist/v$version"
filename="Bucketdeck-macOS.dmg"
destination="$distribution/$filename"

mkdir -p "$distribution"
if [[ -e $destination ]]; then
  echo "Release asset already exists: $destination" >&2
  exit 1
fi

work=$(mktemp -d "$distribution/.release.XXXXXX")
trap 'rm -rf "$work"' EXIT

xcodebuild archive \
  -project "$root/Pro/BucketdeckPro.xcodeproj" \
  -scheme Bucketdeck \
  -configuration Release \
  -destination 'generic/platform=macOS' \
  -derivedDataPath "$root/DerivedData/Release" \
  -archivePath "$work/Bucketdeck.xcarchive" \
  -disableAutomaticPackageResolution \
  CODE_SIGNING_ALLOWED=YES \
  CODE_SIGN_STYLE=Manual \
  CODE_SIGN_IDENTITY="$BUCKETDECK_SIGNING_IDENTITY" \
  DEVELOPMENT_TEAM="$BUCKETDECK_TEAM_ID" \
  ENABLE_HARDENED_RUNTIME=YES \
  CODE_SIGN_INJECT_BASE_ENTITLEMENTS=NO \
  OTHER_CODE_SIGN_FLAGS='--options=runtime --timestamp'

app="$work/Bucketdeck.xcarchive/Products/Applications/Bucketdeck.app"
if [[ ! -d $app ]]; then
  echo "Xcode did not produce Bucketdeck.app in the archive." >&2
  exit 1
fi

actual_version=$(/usr/bin/plutil -extract CFBundleShortVersionString raw -o - "$app/Contents/Info.plist")
if [[ $actual_version != "$version" ]]; then
  echo "Archive version $actual_version does not match requested version $version." >&2
  exit 1
fi

if [[ $(/usr/bin/plutil -extract CFBundleURLTypes xml1 -o - "$app/Contents/Info.plist") != *"<string>bucketdeck</string>"* ]]; then
  echo "The archived app has no Pro in it." >&2
  exit 1
fi

build_number=$(/usr/bin/plutil -extract CFBundleVersion raw -o - "$app/Contents/Info.plist")
echo "Archived Bucketdeck $actual_version (build $build_number) with Pro at $(git -C "$root/Pro" rev-parse --short HEAD)."

archs=" $(/usr/bin/lipo -archs "$app/Contents/MacOS/Bucketdeck") "
if [[ $archs != *" arm64 "* || $archs != *" x86_64 "* ]]; then
  echo "The archived app is not universal (architectures:$archs); expected arm64 and x86_64." >&2
  exit 1
fi

# Xcode signs Sparkle.framework but leaves the helpers inside it with their development signature, which notarization
# refuses. Its XPC services only serve sandboxed apps, which this isn't.
sparkle="$app/Contents/Frameworks/Sparkle.framework"
rm -rf "$sparkle/XPCServices" "$sparkle/Versions/B/XPCServices"
for code in "$sparkle/Versions/B/Autoupdate" "$sparkle/Versions/B/Updater.app" "$sparkle" "$app"; do
  /usr/bin/codesign --force --sign "$BUCKETDECK_SIGNING_IDENTITY" --options runtime --timestamp "$code"
done

/usr/bin/codesign --verify --deep --strict --verbose=2 "$app"

mkdir "$work/volume"
/usr/bin/ditto "$app" "$work/volume/Bucketdeck.app"
ln -s /Applications "$work/volume/Applications"

image="$work/$filename"
/usr/sbin/diskutil image create from \
  --volumeName "Bucketdeck $version" \
  --format UDZO \
  "$work/volume" \
  "$image"

/usr/bin/hdiutil verify "$image"
# Signing the image itself, not only the app inside, lets Gatekeeper verify the download as a whole.
/usr/bin/codesign --sign "$BUCKETDECK_SIGNING_IDENTITY" --timestamp "$image"
/usr/bin/codesign --verify --strict --verbose=2 "$image"
xcrun notarytool submit "$image" \
  --keychain-profile "$BUCKETDECK_NOTARY_PROFILE" \
  --wait \
  --output-format json > "$work/notarization.json"

status=$(/usr/bin/plutil -extract status raw -o - "$work/notarization.json")
if [[ $status != Accepted ]]; then
  cat "$work/notarization.json" >&2
  echo "Notarization was not accepted; no release asset was produced." >&2
  exit 1
fi

xcrun stapler staple "$image"
xcrun stapler validate "$image"
/usr/bin/hdiutil verify "$image"
/usr/sbin/spctl --assess --type open --context context:primary-signature --verbose=2 "$image"

# The feed that installed copies read: this version, its notes without the install section, and the signatures of both
# the DMG and the feed itself. It is made last because stapling changes the DMG.
tools="$root/DerivedData/Release/SourcePackages/artifacts/sparkle/Sparkle/bin"
mkdir "$work/feed"
cp "$image" "$work/feed/$filename"
/usr/bin/sed -e 1d -e '/^## Install$/,$d' "$notes" > "$work/feed/${filename%.dmg}.md"
"$tools/generate_appcast" \
  --ed-key-file "$BUCKETDECK_UPDATE_KEY" \
  --download-url-prefix "https://github.com/koative/bucketdeck/releases/download/v$version/" \
  --link https://bucketdeck.com/changelog/ \
  --embed-release-notes \
  "$work/feed"
"$tools/sign_update" --verify --ed-key-file "$BUCKETDECK_UPDATE_KEY" "$work/feed/appcast.xml"
if ! /usr/bin/grep -q "<sparkle:version>$build_number</sparkle:version>" "$work/feed/appcast.xml"; then
  echo "The update feed does not offer build $build_number." >&2
  exit 1
fi

mv "$work/feed/appcast.xml" "$distribution/appcast.xml"
mv "$image" "$destination"
(
  cd "$distribution"
  /usr/bin/shasum -a 256 "$filename" > "$filename.sha256"
)

echo "Ready to review:"
echo "$destination"
echo "$destination.sha256"
echo "$distribution/appcast.xml"
