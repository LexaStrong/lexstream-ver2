#!/usr/bin/env bash
set -euo pipefail

FLUTTER_DIR="${HOME}/flutter_sdk"

if [ ! -d "${FLUTTER_DIR}" ]; then
  echo "Installing Flutter (stable)..."
  git clone https://github.com/flutter/flutter.git --depth 1 -b stable "${FLUTTER_DIR}"
fi

export PATH="${FLUTTER_DIR}/bin:${PATH}"

flutter --version
flutter config --enable-web --no-analytics
flutter pub get

flutter build web --release --no-wasm-dry-run \
  --dart-define=SIMKL_CLIENT_ID="${SIMKL_CLIENT_ID:-}" \
  --dart-define=SIMKL_CLIENT_SECRET="${SIMKL_CLIENT_SECRET:-}" \
  --dart-define=COMMENTUM_API_URL="${COMMENTUM_API_URL:-}" \
  --dart-define=DISCORD_APP_ID="${DISCORD_APP_ID:-}" \
  --dart-define=PROXY_URL="${PROXY_URL:-}"

ls -la build/web/index.html
