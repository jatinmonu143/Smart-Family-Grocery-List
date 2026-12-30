#!/bin/bash
# Smart Family Grocery List · regenerate offline from the project directory.
set -euo pipefail
cd "$(dirname "$0")"
export PYTHONDONTWRITEBYTECODE=1
export ANDROID_HOME="${ANDROID_HOME:-$HOME/Library/Android/sdk}"
export PATH="$ANDROID_HOME/platform-tools:$ANDROID_HOME/emulator:$PATH"
export CHROME_PATH="${CHROME_PATH:-/Applications/Google Chrome.app/Contents/MacOS/Google Chrome}"
work=build/ig
scripts=instagram_assets/scripts
mkdir -p "$work" instagram_assets/{marketing,preview,raw_screenshots}
mode="${1:-all}"
case "$mode" in
  all|--capture|--validate-only|--proof-locales) ;;
  *) echo 'Use ./generate_instagram_assets.sh [--capture|--validate-only|--proof-locales]' >&2; exit 2;;
esac
if [[ ! -x "$CHROME_PATH" ]]; then
  echo "Set CHROME_PATH to a local Chrome or Chromium executable." >&2; exit 1
fi
py=build/play-tools/python/bin/python
if [[ ! -x "$py" ]] || ! "$py" -c 'import PIL; assert int(PIL.__version__.split(".")[0])>=10' 2>/dev/null; then
  py="$work/python/bin/python"
  if [[ ! -x "$py" ]]; then python3 -m venv "$work/python"; fi
  if ! "$py" -c 'import PIL' 2>/dev/null; then "$py" -m pip install 'Pillow>=10,<14'; fi
fi
export NODE_PATH="$PWD/build/play-tools/node_modules:$PWD/$work/tools/node_modules${NODE_PATH:+:$NODE_PATH}"
if ! node -e "require('playwright-core')" 2>/dev/null; then
  npm install --no-fund --no-audit --ignore-scripts --prefix "$work/tools" playwright-core@1.66.1
fi
if [[ "$mode" = --capture ]]; then "$py" -u "$scripts/capture.py"; fi
if [[ "$mode" != --validate-only ]]; then
  "$py" "$scripts/prepare.py"
  if [[ "$mode" = --proof-locales ]]; then
    for lang in hi hinglish; do node "$scripts/render.cjs" "$lang"; done
    "$py" "$scripts/locale_kits.py"
  fi
  node "$scripts/render.cjs"
fi
"$py" "$scripts/validate.py"
"$py" "$scripts/gallery.py"
node "$scripts/test_gallery.cjs"
"$py" "$scripts/package.py"
echo "Open instagram_assets/preview/index.html"

