#!/usr/bin/env bash
set -euo pipefail

FLUTTER_VERSION="3.41.2"

if command -v flutter >/dev/null 2>&1 && flutter --version | grep -Fq "Flutter ${FLUTTER_VERSION}"; then
  FLUTTER_BIN="$(command -v flutter)"
else
  FLUTTER_ROOT="${HOME}/.cache/flutter-${FLUTTER_VERSION}"
  if [[ ! -x "${FLUTTER_ROOT}/bin/flutter" ]]; then
    git clone --depth 1 --branch "${FLUTTER_VERSION}" \
      https://github.com/flutter/flutter.git "${FLUTTER_ROOT}"
  fi
  FLUTTER_BIN="${FLUTTER_ROOT}/bin/flutter"
fi

"${FLUTTER_BIN}" config --enable-web
"${FLUTTER_BIN}" pub get
"${FLUTTER_BIN}" build web --release
