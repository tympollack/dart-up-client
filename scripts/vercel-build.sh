#!/usr/bin/env bash
set -euo pipefail

# Provision or reuse cached Flutter stable SDK on Vercel runners.
FLUTTER_DIR="${VERCEL_CACHE_DIR:-$HOME}/.flutter"
if [ ! -x "$FLUTTER_DIR/bin/flutter" ]; then
  echo "[vercel-build] Cloning Flutter stable SDK into $FLUTTER_DIR..."
  git clone --depth 1 --branch stable https://github.com/flutter/flutter.git "$FLUTTER_DIR"
fi

export PATH="$FLUTTER_DIR/bin:$PATH"

flutter config --enable-web
flutter pub get

SUPABASE_URL="${SUPABASE_URL:-https://rweehbzsflhhtwjrjnvy.supabase.co}"
SUPABASE_ANON_KEY="${SUPABASE_ANON_KEY:-}"
HUB_API_URL="${HUB_API_URL:-https://hub-stag.sunshade.icu}"

DART_DEFINES=(
  "--dart-define=SUPABASE_URL=${SUPABASE_URL}"
  "--dart-define=HUB_API_URL=${HUB_API_URL}"
)

if [ -n "$SUPABASE_ANON_KEY" ]; then
  DART_DEFINES+=("--dart-define=SUPABASE_ANON_KEY=${SUPABASE_ANON_KEY}")
else
  echo "[vercel-build] WARNING: SUPABASE_ANON_KEY is not set; guest sign-in will run without Supabase initialization."
fi

flutter build web --release "${DART_DEFINES[@]}"

if [ -f package.json ]; then
  npm ci
  npm run health:emit
  npm run health:verify
fi
