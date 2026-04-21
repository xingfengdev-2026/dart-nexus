#!/usr/bin/env bash
# Build the Go mobile .aar for Android and copy it to the app's libs/ directory.
#
# Prerequisites:
#   go install golang.org/x/mobile/cmd/gomobile@latest
#   gomobile init
#
# Usage:
#   cd dart-nexus
#   ./build_gomobile.sh

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
GO_DIR="$SCRIPT_DIR/go"
LIBS_DIR="$SCRIPT_DIR/android/app/libs"

mkdir -p "$LIBS_DIR"

echo "==> Fetching Go dependencies..."
cd "$GO_DIR"
go mod tidy

echo "==> Building gomobile .aar (android/arm64 + android/arm + android/amd64)..."
gomobile bind \
    -target=android/arm64,android/arm,android/amd64 \
    -androidapi 21 \
    -o "$LIBS_DIR/mobile.aar" \
    ./mobile/

echo "==> Done! mobile.aar written to $LIBS_DIR/"
ls -lh "$LIBS_DIR/mobile.aar"
