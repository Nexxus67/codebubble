#!/usr/bin/env bash
# Builds and signs build/codebubble.app so codebubble has its own Accessibility (TCC) identity
# instead of borrowing the terminal's.
set -euo pipefail

cd "$(dirname "${BASH_SOURCE[0]}")"

if [ "$(uname)" != "Darwin" ]; then
    echo "error: build-app.sh must run on macOS (found: $(uname))." >&2
    exit 1
fi
for tool in swiftc codesign; do
    if ! command -v "$tool" >/dev/null 2>&1; then
        echo "error: '$tool' not found. Install the Xcode Command Line Tools: xcode-select --install" >&2
        exit 1
    fi
done

identity="${CODESIGN_IDENTITY:--}"
app="build/codebubble.app"

rm -rf "$app"
mkdir -p "$app/Contents/MacOS"

echo "==> Compiling (native arch: $(uname -m))"
swiftc -O codebubble.swift -o "$app/Contents/MacOS/codebubble"
cp Info.plist "$app/Contents/Info.plist"

echo "==> Signing with identity: $identity"
codesign --force --options runtime --entitlements codebubble.entitlements \
    --sign "$identity" "$app"
codesign --verify --strict --verbose=2 "$app"

echo
echo "Built and signed: $PWD/$app"
echo
echo "Next steps:"
echo "  1. open \"$app\""
echo "  2. When macOS asks, grant Accessibility to 'codebubble'"
echo "     (System Settings > Privacy & Security > Accessibility), then relaunch it."
echo "  3. Do NOT grant Accessibility to your terminal. If you granted it earlier for the old"
echo "     'run from the terminal' flow, you can remove that grant now."

if [ "$identity" = "-" ]; then
    echo
    echo "WARNING: signed ad-hoc (CODESIGN_IDENTITY not set). Every rebuild changes the code"
    echo "signature, so macOS will ask for Accessibility again after each build."
    echo "Use a stable identity instead, e.g. an Apple Development certificate or a self-signed"
    echo "code-signing certificate made in Keychain Access (Certificate Assistant > Create a"
    echo "Certificate > Type: Code Signing), then:"
    echo "  CODESIGN_IDENTITY=\"My Certificate Name\" ./build-app.sh"
fi
