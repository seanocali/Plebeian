#!/usr/bin/env bash
# Verify and cache the published FlutterTV engine, then configure Xcode.
#
# Usage:
#   tvos/scripts/fetch_engine.sh
#
# Env overrides:
#   FLUTTER_TVOS_ENGINE_CACHE — root dir for cached engines (default: ~/.cache/flutter-tvos-engine)
#   FLUTTER_TVOS_RELEASES_URL — base URL for the FlutterTV engine-artifacts repository

set -euo pipefail

TVOS_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
REPO_ROOT="$(cd "${TVOS_DIR}/.." && pwd)"

VERSION_FILE="${TVOS_DIR}/engine.version"
RELEASE_FILE="${TVOS_DIR}/engine.release"
SHA256_FILE="${TVOS_DIR}/engine.sha256"
if [[ ! -f "$VERSION_FILE" || ! -f "$RELEASE_FILE" || ! -s "$SHA256_FILE" ]]; then
  echo "error: FlutterTV engine metadata is missing" >&2
  exit 1
fi
VERSION="$(tr -d '[:space:]' < "$VERSION_FILE")"
RELEASE="$(tr -d '[:space:]' < "$RELEASE_FILE")"
if [[ ! "$VERSION" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ || ! "$RELEASE" =~ ^engine-[0-9a-f]{40}$ ]]; then
  echo "error: expected a Flutter version and FlutterTV engine release tag" >&2
  exit 1
fi

# Locate a host Flutter SDK for flutter CLI invocation during the build.
if [[ -n "${FLUTTER_ROOT:-}" ]]; then
  FLUTTER_ROOT_RESOLVED="$FLUTTER_ROOT"
elif command -v flutter >/dev/null 2>&1; then
  FLUTTER_ROOT_RESOLVED="$(dirname "$(dirname "$(command -v flutter)")")"
else
  echo "error: couldn't find Flutter SDK — set FLUTTER_ROOT or put flutter on PATH" >&2
  exit 1
fi
SDK_VERSION="$("$FLUTTER_ROOT_RESOLVED/bin/flutter" --version --machine | python3 -c 'import json, sys; print(json.load(sys.stdin)["frameworkVersion"])')"
if [[ "$SDK_VERSION" != "$VERSION" ]]; then
  echo "error: the FlutterTV engine requires Flutter ${VERSION}; found ${SDK_VERSION}" >&2
  exit 1
fi

CACHE_ROOT="${FLUTTER_TVOS_ENGINE_CACHE:-$HOME/.cache/flutter-tvos-engine}"
RELEASES_URL="${FLUTTER_TVOS_RELEASES_URL:-https://github.com/fluttertv/engine-artifacts}"
MANIFEST_SHA="$(tr -d '\r' < "$SHA256_FILE" | shasum -a 256 | awk '{print $1}')"
ENGINE_DIR="${CACHE_ROOT}/${RELEASE}-${MANIFEST_SHA}"
STAMP="${ENGINE_DIR}/.installed"

if [[ ! -f "$STAMP" ]]; then
  mkdir -p "$CACHE_ROOT"
  stage="$(mktemp -d "${CACHE_ROOT}/.engine.XXXXXX")"
  trap 'rm -rf "$stage"' EXIT
  mkdir -p "$stage/out"
  while read -r digest archive extra; do
    if [[ ! "$digest" =~ ^[0-9a-f]{64}$ || ! "$archive" =~ ^[a-z0-9_]+\.zip$ || -n "$extra" ]]; then
      echo "error: invalid FlutterTV checksum entry" >&2
      exit 1
    fi
    url="${RELEASES_URL}/releases/download/${RELEASE}/${archive}"
    echo "[fetch_engine] downloading ${url}"
    curl -fL --progress-bar -o "$stage/$archive" "$url"
    (cd "$stage" && printf '%s  %s\n' "$digest" "$archive" | shasum -a 256 -c -)
    unzip -q "$stage/$archive" -d "$stage/out"
    rm -f "$stage/$archive"
  done < <(tr -d '\r' < "$SHA256_FILE")

  for variant in host_debug_unopt host_release tvos_debug_sim_arm64 tvos_release_arm64; do
    if [[ ! -d "$stage/out/$variant" ]]; then
      echo "error: missing FlutterTV engine output: $variant" >&2
      exit 1
    fi
  done
  printf '%s\n' "$VERSION" > "$stage/.installed"
  # Publish the whole cache at once. A concurrent process may win the rename.
  python3 - "$stage" "$ENGINE_DIR" <<'PY'
import errno
import os
from pathlib import Path
import sys

source, destination = map(Path, sys.argv[1:])
try:
    os.rename(source, destination)
except OSError as error:
    if error.errno not in (errno.EEXIST, errno.ENOTEMPTY) or not (destination / '.installed').is_file():
        raise
PY
  trap - EXIT
  rm -rf "$stage"
else
  echo "[fetch_engine] using verified cached engine at $ENGINE_DIR"
fi

# Read version name/number from pubspec so Generated.xcconfig matches the app.
PUBSPEC="${REPO_ROOT}/pubspec.yaml"
PUB_NAME=""
PUB_NUMBER=""
if [[ -f "$PUBSPEC" ]]; then
  VER_LINE="$(awk '/^version:/ {print $2; exit}' "$PUBSPEC" | tr -d '"')"
  if [[ -n "$VER_LINE" ]]; then
    PUB_NAME="${VER_LINE%+*}"
    if [[ "$VER_LINE" == *+* ]]; then
      PUB_NUMBER="${VER_LINE#*+}"
    fi
  fi
fi
PUB_NAME="${PUB_NAME:-1.0.0}"
PUB_NUMBER="${PUB_NUMBER:-1}"

# tvOS deployment target is hard-coded at the Podfile / project level to 15.0.
# Write Generated.xcconfig so Xcode (and the Run Script phase) see the engine.
GEN_XC="${TVOS_DIR}/Flutter/Generated.xcconfig"
mkdir -p "$(dirname "$GEN_XC")"
cat > "$GEN_XC" <<EOF
FLUTTER_ROOT=${FLUTTER_ROOT_RESOLVED}
FLUTTER_APPLICATION_PATH=${REPO_ROOT}
FLUTTER_TARGET=lib/main.dart
FLUTTER_BUILD_NAME=${PUB_NAME}
FLUTTER_BUILD_NUMBER=${PUB_NUMBER}
TVOS_DEPLOYMENT_TARGET=15.0
FLUTTER_LOCAL_ENGINE=${ENGINE_DIR}
PODS_ROOT=${TVOS_DIR}/Pods
EOF

echo
echo "Engine ready. Wrote $GEN_XC with:"
echo "  FLUTTER_LOCAL_ENGINE=$ENGINE_DIR"
echo "  FLUTTER_BUILD_NAME=$PUB_NAME"
echo "  FLUTTER_BUILD_NUMBER=$PUB_NUMBER"
echo
echo "Next: open tvos/Runner.xcworkspace in Xcode and build."
