#!/bin/bash
# Build a Release copy of SnapShadows and install it at a fixed path, so the Dock icon
# and login items keep pointing at the latest build.
#
#   ./scripts/install.sh            install to /Applications/SnapShadows.app
#   INSTALL_DIR=~/Apps ./scripts/install.sh
#   ./scripts/install.sh --force    replace a copy that is running right now
#
# Signs with the "Apple Development" identity for team MJ53Q33F9P when it is in the
# keychain, otherwise ad hoc. Never touches captures, preferences or other user data.
set -euo pipefail
cd "$(dirname "$0")/.."

app="SnapShadows"
team="MJ53Q33F9P"
force=0
for argument in "$@"; do
    case "$argument" in
        --force) force=1 ;;
        -h|--help) sed -n '2,10p' "$0"; exit 0 ;;
        *) echo "Unknown option: $argument" >&2; exit 2 ;;
    esac
done

install_dir="${INSTALL_DIR:-/Applications}"
destination="$install_dir/$app.app"
derived="${SNAP_DERIVED_DATA:-$PWD/.build/DerivedData}"

if [[ ! -d "$install_dir" || ! -w "$install_dir" ]]; then
    echo "Can’t write to $install_dir. Create it or choose another folder with INSTALL_DIR." >&2
    exit 1
fi

# Refuse to swap out an app that is running from the destination, unless asked to.
if pgrep -f "^$destination/Contents/MacOS/$app" >/dev/null 2>&1; then
    if [[ $force -eq 0 ]]; then
        echo "$app is running from $destination." >&2
        echo "Quit it first (menu bar icon → ⋯ → Quit), or run again with --force." >&2
        exit 1
    fi
    echo "Replacing a running copy (--force). Quit and reopen $app afterwards to use the new build."
fi

echo "Building Release…"
xcodebuild -project "$app.xcodeproj" -scheme "$app" -configuration Release \
    -destination 'generic/platform=macOS' -derivedDataPath "$derived" build -quiet
product="$derived/Build/Products/Release/$app.app"
[[ -d "$product" ]] || { echo "Build product missing at $product" >&2; exit 1; }

# Pick the Apple Development identity whose certificate belongs to the team.
identity="-"
while read -r hash name; do
    subject=$(security find-certificate -Z -a -c "$name" -p 2>/dev/null |
        openssl x509 -noout -subject 2>/dev/null || true)
    if [[ "$subject" == *"OU=$team"* || "$subject" == *"OU = $team"* ]]; then
        identity="$hash"
        break
    fi
done < <(security find-identity -v -p codesigning 2>/dev/null |
    sed -n 's/^ *[0-9]*) \([0-9A-F]\{40\}\) "\(Apple Development:[^"]*\)"$/\1 \2/p')

staging="$install_dir/.$app.app.installing-$$"
previous="$destination.previous"
cleanup() { [[ -e "$staging" ]] && rm -rf "$staging"; return 0; }
trap cleanup EXIT

ditto "$product" "$staging"
if [[ "$identity" == "-" ]]; then
    echo "Signing ad hoc (no Apple Development identity for team $team in the keychain)."
else
    echo "Signing with Apple Development identity $identity (team $team)."
fi
codesign --force --options runtime --timestamp=none \
    --entitlements "$app/Resources/$app.entitlements" --sign "$identity" "$staging"
codesign --verify --deep --strict --verbose=1 "$staging"

# Swap in place: keep the old copy until the new one is at the final path.
rm -rf "$previous"
if [[ -e "$destination" ]]; then
    mv "$destination" "$previous"
fi
if ! mv "$staging" "$destination"; then
    echo "Couldn’t move the new build into place. Restoring the previous copy." >&2
    [[ -e "$previous" ]] && mv "$previous" "$destination"
    exit 1
fi
rm -rf "$previous"
codesign --verify --deep --strict "$destination"

version=$(/usr/libexec/PlistBuddy -c "Print :CFBundleShortVersionString" "$destination/Contents/Info.plist")
build=$(/usr/libexec/PlistBuddy -c "Print :CFBundleVersion" "$destination/Contents/Info.plist")
echo "Installed $app $version ($build) at $destination"
