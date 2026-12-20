#!/usr/bin/env bash
# Build Flutter web trên Vercel (máy build của Vercel không có sẵn Flutter).
set -euo pipefail
# Ban Preview (PR) thuong khong co bien API_BASE_URL: dung server Render chinh.
# Ban Production van bat buoc phai dat bien nay.
if [ -z "${API_BASE_URL:-}" ] && [ "${VERCEL_ENV:-}" != "production" ]; then
  API_BASE_URL=https://di-cho-thong-minh.onrender.com/it4788
  echo "API_BASE_URL chua dat, dung mac dinh $API_BASE_URL"
fi
: "${API_BASE_URL:?Chua dat bien moi truong API_BASE_URL tren Vercel, vd https://ten-server.onrender.com/it4788}"
FLUTTER_VERSION=3.47.7
[ -x .flutter/bin/flutter ] || git clone --depth 1 -b "$FLUTTER_VERSION" https://github.com/flutter/flutter.git .flutter
.flutter/bin/flutter config --no-analytics --enable-web >/dev/null
.flutter/bin/flutter pub get
.flutter/bin/flutter build web --release --dart-define=API_BASE_URL="$API_BASE_URL"
