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

# A name match alone isn't proof that this is our own app. Check again after
# the build in case the app launched or the destination changed meanwhile.
check_destination() {
    if [[ -L "$destination" ]]; then
        echo "Refusing to replace a symbolic link at $destination." >&2
        exit 1
    fi
    [[ -e "$destination" ]] || return 0
    local identifier
    identifier=$(plutil -extract CFBundleIdentifier raw "$destination/Contents/Info.plist" 2>/dev/null || true)
    if [[ "$identifier" != studio.shadowfetch.snapshadows ]]; then
        echo "An unrelated or unreadable item occupies $destination. It has been preserved." >&2
        exit 1
    fi
    if ps -axo comm= | grep -Fx "$destination/Contents/MacOS/$app" >/dev/null; then
        if [[ $force -eq 0 ]]; then
            echo "Quit $app before updating it, or use --force." >&2
            exit 1
        fi
        echo "Reopen $app after replacement to use the new build."
    fi
}
check_destination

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

# Use a unique private directory on the destination volume. Never reuse or
# erase a .previous directory that may hold the only copy from an interrupted install.
work=$(mktemp -d "$install_dir/.$app-install.XXXXXX")
staging="$work/$app.app"
previous="$work/previous.app"
cleanup() {
    if [[ -e "$previous" ]]; then
        if [[ ! -e "$destination" && ! -L "$destination" ]]; then
            mv "$previous" "$destination" || echo "Restore the earlier app from $previous" >&2
        else
            echo "Earlier app preserved at $previous" >&2
        fi
    fi
    if [[ ! -e "$previous" ]]; then
        [[ ! -e "$staging" ]] || rm -rf "$staging"
        rmdir "$work" 2>/dev/null || true
    fi
}
trap cleanup EXIT

ditto "$product" "$staging"
if [[ "$identity" == "-" ]]; then
    echo "Signing ad hoc (no Apple Development identity for team $team in the keychain)."
else
    echo "Signing with Apple Development."
fi
codesign --force --options runtime --timestamp=none \
    --entitlements "$app/Resources/$app.entitlements" --sign "$identity" "$staging"
codesign --verify --deep --strict --verbose=1 "$staging"

check_destination
if [[ -e "$destination" ]]; then
    mv "$destination" "$previous"
fi
mv "$staging" "$destination"
if ! codesign --verify --deep --strict "$destination"; then
    echo "Installed signature failed verification. Reverting the update." >&2
    mv "$destination" "$staging"
    exit 1
fi
# Only remove our own displaced copy, after verifying the replacement.
[[ ! -e "$previous" ]] || rm -rf "$previous"

version=$(/usr/libexec/PlistBuddy -c "Print :CFBundleShortVersionString" "$destination/Contents/Info.plist")
build=$(/usr/libexec/PlistBuddy -c "Print :CFBundleVersion" "$destination/Contents/Info.plist")
echo "Installed $app $version ($build) at $destination"
