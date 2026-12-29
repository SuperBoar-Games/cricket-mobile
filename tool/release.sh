#!/usr/bin/env bash
# API=https://... ACCOUNTS=https://... RELEASES=owner/name tool/release.sh NAME FOLDER
# Builds FOLDER/gullysquare-NAME-CODE-arm64.apk, signed for release. The app reads NAME and CODE from the file's name.
set -euo pipefail

: "${API:?the address of the server}" "${ACCOUNTS:?the address of the sign-in service}" "${RELEASES:?owner/name of the public repository with the releases}"
name=${1:?a version name, such as 0.0.1} folder=$(realpath -m "${2:?a folder for the file}")
[[ $name =~ ^[A-Za-z0-9.-]+$ ]] || { echo "The name may have letters, digits, dots and dashes only." >&2; exit 1; }
cd "$(dirname "$0")/.."

# Minutes since 1970: grows with every build, whatever the branch, and stays under Android's limit until the year 5900.
code=$(($(date +%s) / 60))
look=()
[[ $name == nightly-* ]] && look=(--dart-define=NIGHTLY=true)
flutter build apk --release --target-platform "${PLATFORMS:-android-arm64}" --build-name "$name" --build-number "$code" \
    --dart-define="API=$API" --dart-define="ACCOUNTS=$ACCOUNTS" --dart-define="RELEASES=$RELEASES" "${look[@]}"
built=build/app/outputs/flutter-apk/app-release.apk

tools=$(find "$ANDROID_HOME/build-tools" -mindepth 1 -maxdepth 1 | sort -V | tail -1)
signer=$("$tools/apksigner" verify --print-certs "$built")
if grep -q "CN=Android Debug" <<<"$signer"; then
    echo "Signed with the debug key, so no phone could update to it. See README.md, Releases." >&2
    exit 1
fi
info=$("$tools/aapt2" dump badging "$built")
grep -q "versionCode='$code' versionName='$name'" <<<"$info" || { echo "The file does not have version $name ($code)." >&2; exit 1; }

mkdir -p "$folder"
cp "$built" "$folder/gullysquare-$name-$code-arm64.apk"
echo "$folder/gullysquare-$name-$code-arm64.apk"
