#!/usr/bin/env bash
# Netlify build: installs the Flutter SDK (not preinstalled on Netlify) and builds the web app.
set -euo pipefail

# Keep in sync with .fvmrc and the GitHub Actions workflow.
FLUTTER_VERSION="${FLUTTER_VERSION:-3.47.1}"
FLUTTER_DIR="${HOME}/flutter_sdk"

RELEASES_BASE="https://storage.googleapis.com/flutter_infra_release/releases"

# Download the official SDK archive (no git clone needed).
if [ ! -x "${FLUTTER_DIR}/bin/flutter" ]; then
  echo "Installing Flutter ${FLUTTER_VERSION}..."
  rm -rf "${FLUTTER_DIR}"
  ARCHIVE="stable/linux/flutter_linux_${FLUTTER_VERSION}-stable.tar.xz"
  if ! curl -fsSI "${RELEASES_BASE}/${ARCHIVE}" >/dev/null; then
    echo "Flutter ${FLUTTER_VERSION} archive not found, using the latest stable release."
    ARCHIVE="$(curl -fsSL "${RELEASES_BASE}/releases_linux.json" | python3 -c 'import json,sys;d=json.load(sys.stdin);h=d["current_release"]["stable"];print(next(r["archive"] for r in d["releases"] if r["hash"]==h))')"
  fi
  ARCHIVE_VERSION="$(basename "${ARCHIVE}" | sed -E 's/^flutter_linux_(v?)(.*)-stable\.tar\.xz$/\2/')"
  TMP_DIR="$(mktemp -d)"
  curl -fsSL "${RELEASES_BASE}/${ARCHIVE}" | tar -xJ -C "${TMP_DIR}"
  mkdir -p "$(dirname "${FLUTTER_DIR}")"
  mv "${TMP_DIR}/flutter" "${FLUTTER_DIR}"
  rm -rf "${TMP_DIR}"
  echo "${ARCHIVE_VERSION}" > "${FLUTTER_DIR}/.netlify-sdk-version"
fi

# The SDK archive is a git checkout owned by another user; let git read it.
export GIT_CONFIG_COUNT=1
export GIT_CONFIG_KEY_0=safe.directory
export GIT_CONFIG_VALUE_0='*'

export PATH="${FLUTTER_DIR}/bin:${PATH}"

flutter --version >/dev/null 2>&1 || true

# Flutter reads its own version through git commands. Where those aren't permitted it
# reports "0.0.0-unknown" and pub refuses to resolve packages, so fill in the version
# cache from the downloaded release instead.
VERSION_FILE="${FLUTTER_DIR}/bin/cache/flutter.version.json"
if [ -f "${VERSION_FILE}" ] && grep -q '"frameworkVersion": "0.0.0-unknown"' "${VERSION_FILE}"; then
  echo "Flutter could not detect its version via git; writing it from the release archive."
  SDK_VERSION="$(cat "${FLUTTER_DIR}/.netlify-sdk-version" 2>/dev/null || echo "${FLUTTER_VERSION}")"
  SDK_REVISION="$(cd "${FLUTTER_DIR}" && git rev-parse HEAD 2>/dev/null)" || SDK_REVISION="unknown"
  SDK_DATE="$(cd "${FLUTTER_DIR}" && git log -n 1 --pretty=format:%ad --date=iso 2>/dev/null)" || SDK_DATE="1970-01-01 00:00:00 +0000"
  python3 - "${VERSION_FILE}" "${SDK_VERSION}" "${SDK_REVISION}" "${SDK_DATE}" <<'PY'
import json, sys
path, version, revision, date = sys.argv[1:5]
data = json.load(open(path))
data.update({
    "frameworkVersion": version,
    "flutterVersion": version,
    "channel": "stable",
    "repositoryUrl": "https://github.com/flutter/flutter.git",
    "frameworkRevision": revision,
    "frameworkCommitDate": date,
})
json.dump(data, open(path, "w"), indent=2)
PY
fi

flutter --version
flutter config --enable-web --no-analytics

# Git-hosted pub packages are downloaded as GitHub archives at the commits pinned in
# pubspec.lock and wired in through a temporary pubspec_overrides.yaml, so the build
# works even where git clone is unavailable. The repo files are restored afterwards.
GIT_DEPS_DIR="$(mktemp -d)"
cp pubspec.lock "${GIT_DEPS_DIR}/pubspec.lock.orig"
restore_repo() {
  cp "${GIT_DEPS_DIR}/pubspec.lock.orig" pubspec.lock
  rm -f pubspec_overrides.yaml
}
trap restore_repo EXIT

OVERRIDES="dependency_overrides:"
while read -r name repo commit subpath; do
  dest="${GIT_DEPS_DIR}/${name}"
  mkdir -p "${dest}"
  echo "Fetching ${name} (${repo}@${commit:0:7})..."
  curl -fsSL "https://codeload.github.com/${repo}/tar.gz/${commit}" | tar -xz -C "${dest}" --strip-components=1
  OVERRIDES+=$'\n'"  ${name}:"$'\n'"    path: ${dest}/${subpath}"
done <<'DEPS'
better_player frostnova721/betterplayer 73db98a7849ea582643e1870d59ac7d79fb743cd .
commentum_client frostnova721/commentum_client 6cd43f44cc05db301271807fdced125e28fbde9e .
dart_discord_presence frostnova721/dart_discord_presence cebf5c13885d2c4943473a1f7f7957b3c11f3467 .
eira_dart frostnova721/eira_dart c6f0f314f81f84f517d65d57f6d97c7d319db3d3 .
fvp frostnova721/fvp 4cc948be38e5d9a644f74d2bc6919ec0243adf06 .
window_manager YuiHrsw/window_manager 2fdb7941a01fb89d59b4019b5721faf5163b8f2e packages/window_manager
DEPS
printf '%s\n' "${OVERRIDES}" > pubspec_overrides.yaml

flutter pub get

# .env is gitignored, so on Netlify the values come from project environment variables.
# A local .env file is still honoured if present.
if [ -f .env ]; then
  DEFINES=(--dart-define-from-file=.env)
else
  DEFINES=(
    --dart-define=SIMKL_CLIENT_ID="${SIMKL_CLIENT_ID:-}"
    --dart-define=SIMKL_CLIENT_SECRET="${SIMKL_CLIENT_SECRET:-}"
    --dart-define=COMMENTUM_API_URL="${COMMENTUM_API_URL:-}"
    --dart-define=DISCORD_APP_ID="${DISCORD_APP_ID:-}"
    --dart-define=PROXY_URL="${PROXY_URL:-}"
  )
fi

flutter build web --release --no-wasm-dry-run "${DEFINES[@]}"

ls -la build/web/index.html
