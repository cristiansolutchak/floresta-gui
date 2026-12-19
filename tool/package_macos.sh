#!/usr/bin/env bash
# Packages the release build of the macOS app as a .dmg.
#
#   tool/build_app.sh production
#   tool/package_macos.sh [--out dist]
#
# Signing and notarization run only when their credentials are provided:
#   FLORESTA_CODESIGN_IDENTITY  "Developer ID Application: Name (TEAMID)"
#   FLORESTA_NOTARY_PROFILE     a `xcrun notarytool store-credentials` profile
# Without an identity the app is ad-hoc signed and the .dmg is named
# "-unsigned": it opens only after the user overrides Gatekeeper, so it is
# for testing, never for distribution. Nothing is uploaded or published.
set -euo pipefail

die() { echo "package_macos: $*" >&2; exit 1; }
log() { echo "package_macos: $*" >&2; }

root="$(cd "$(dirname "$0")/.." && pwd)"
out="$root/dist"
[[ "${1:-}" == --out ]] && out="$2"
app="$root/build/macos/Build/Products/Release/Floresta.app"
[[ -d "$app" ]] || die "no release build at $app (run tool/build_app.sh first)"

version="$(awk '/^version:/ { split($2, v, "+"); print v[1] }' "$root/pubspec.yaml")"
# The in-app updater refuses a bundle whose short version is not exactly
# major.minor.patch (tool/build_app.sh passes it).
short="$(/usr/libexec/PlistBuddy -c 'Print CFBundleShortVersionString' "$app/Contents/Info.plist")"
[[ "$short" == "${version%%-*}" ]] ||
  die "Info.plist says $short, the app updater needs ${version%%-*}: build with tool/build_app.sh"
arch="$(lipo -archs "$app/Contents/MacOS/Floresta")"
[[ "$arch" == *" "* ]] && arch=universal
identity="${FLORESTA_CODESIGN_IDENTITY:-}"
suffix=""
[[ -z "$identity" ]] && suffix="-unsigned"
name="Floresta-$version-macos-$arch$suffix"
mkdir -p "$out"
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT

# Package only builds made by tool/build_app.sh production, which refuses
# development keys (a compiled define cannot be detected afterwards).
cp -R "$app" "$work/Floresta.app"
# The licences travel inside the app (signed with it), not loose in the
# .dmg window.
cp "$root/LICENSE-MIT" "$root/LICENSE-APACHE" "$work/Floresta.app/Contents/Resources/"
entitlements="$root/macos/Runner/Release.entitlements"
if [[ -n "$identity" ]]; then
  log "signing with $identity (hardened runtime)"
  codesign --force --deep --options runtime --timestamp \
    --entitlements "$entitlements" --sign "$identity" "$work/Floresta.app"
else
  log "no FLORESTA_CODESIGN_IDENTITY: ad-hoc signature (not distributable)"
  codesign --force --deep --sign - --entitlements "$entitlements" "$work/Floresta.app"
fi
codesign --verify --deep --strict "$work/Floresta.app"
if [[ -n "${FLORESTA_NOTARY_PROFILE:-}" ]]; then
  [[ -n "$identity" ]] || die "notarization needs a Developer ID signature"
  log "notarizing the app (profile $FLORESTA_NOTARY_PROFILE)"
  ditto -c -k --keepParent "$work/Floresta.app" "$work/notarize.zip"
  xcrun notarytool submit "$work/notarize.zip" \
    --keychain-profile "$FLORESTA_NOTARY_PROFILE" --wait
  xcrun stapler staple "$work/Floresta.app"
fi
# The in-app updater's package: the app alone, zipped with ditto
# so permissions, symlinks and the signature survive.
zip="$out/$name.zip"
rm -f "$zip"
ditto -c -k --keepParent "$work/Floresta.app" "$zip"

# The .dmg window: the app, Applications and the background that tells
# you to drag one onto the other (tool/macos/dmg_settings.py). dmgbuild
# writes the window's layout itself, without scripting Finder, so this also
# works without a logged-in session. It runs from a pinned virtualenv.
venv="$root/build/macos/dmgbuild-venv"
if [[ ! -x "$venv/bin/dmgbuild" ]]; then
  log "installing dmgbuild 1.6.5 into $venv"
  python3 -m venv "$venv"
  "$venv/bin/pip" install --quiet --disable-pip-version-check \
    dmgbuild==1.6.5 ds_store==1.3.1 mac_alias==2.2.2
fi
# macOS 26.2's Finder hides the background when the layout also holds a
# bookmark to it (pBBk). dmgbuild 1.6.7 stopped writing it (dmgbuild #273,
# PR #275), but needs Python 3.10 and macOS ships 3.9, so the pinned 1.6.5
# gets the same one-line change.
"$venv/bin/python" -I - "$venv" <<'PY' || die "could not patch dmgbuild"
import glob, sys
[core] = glob.glob(sys.argv[1] + "/lib/python3*/site-packages/dmgbuild/core.py")
src = open(core).read()
old = "                if background_bmk:\n"
new = "                if False:  # floresta-gui: no pBBk (dmgbuild #273)\n"
if new not in src:
    if src.count(old) != 1:
        sys.exit("dmgbuild/core.py changed: the pBBk patch no longer applies")
    open(core, "w").write(src.replace(old, new))
PY
bg2x="$root/tool/macos/dmg-background@2x.png"
[[ -f "$bg2x" ]] || die "no $bg2x"
sips -z 420 660 "$bg2x" --out "$work/background.png" >/dev/null
cp "$bg2x" "$work/background@2x.png"
tiffutil -cathidpicheck "$work/background.png" "$work/background@2x.png" \
  -out "$work/background.tiff" 2>/dev/null
dmg="$out/$name.dmg"
rm -f "$dmg"
"$venv/bin/dmgbuild" -s "$root/tool/macos/dmg_settings.py" \
  -D app="$work/Floresta.app" -D background="$work/background.tiff" \
  -D icon="$work/Floresta.app/Contents/Resources/AppIcon.icns" \
  "Floresta $version" "$dmg" >/dev/null
hdiutil verify -quiet "$dmg"
[[ -n "$identity" ]] && codesign --force --sign "$identity" --timestamp "$dmg"

if [[ -n "${FLORESTA_NOTARY_PROFILE:-}" ]]; then
  [[ -n "$identity" ]] || die "notarization needs a Developer ID signature"
  log "notarizing (profile $FLORESTA_NOTARY_PROFILE)"
  xcrun notarytool submit "$dmg" --keychain-profile "$FLORESTA_NOTARY_PROFILE" --wait
  xcrun stapler staple "$dmg"
  spctl --assess --type open --context context:primary-signature -v "$dmg"
else
  log "no FLORESTA_NOTARY_PROFILE: not notarized"
fi

shasum -a 256 "$dmg" | tee "$dmg.sha256"
shasum -a 256 "$zip" | tee "$zip.sha256"
log "wrote $dmg and $zip"
