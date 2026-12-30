#!/bin/bash
# macOS · run from any directory
set -euo pipefail
cd "$(dirname "$0")/.."
export ANDROID_HOME="${ANDROID_HOME:-$HOME/Library/Android/sdk}"
export PATH="$ANDROID_HOME/platform-tools:$ANDROID_HOME/emulator:$PATH"
export PYTHONDONTWRITEBYTECODE=1
base=build/play-tools
scripts=play_store_assets/scripts
mkdir -p "$base"
py="$base/python/bin/python"
if [[ ! -x "$py" ]]; then python3 -m venv "$base/python"; fi
if ! "$py" -c 'import PIL; assert PIL.__version__=="13.0.0"' 2>/dev/null; then
  "$py" -m pip install --disable-pip-version-check 'Pillow==13.0.0'
fi
case "${1:-all}" in
  all)
    "$py" "$scripts/build_capture.py"
    "$py" -u "$scripts/devices.py"
    "$py" "$scripts/render.py"
    ;;
  --render-only) "$py" "$scripts/render.py" ;;
  --validate-only) ;;
  *) echo "Usage: $0 [--render-only|--validate-only]" >&2; exit 2 ;;
esac
"$py" "$scripts/gallery.py"
