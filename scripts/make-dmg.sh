#!/usr/bin/env bash
# ChessTab.app'ten sürükle-bırak kurulumlu DMG üretir.
# Kullanım: ./scripts/make-dmg.sh [ChessTab.app] [çıktı.dmg]
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")/.."
app="${1:-dist/ChessTab.app}"
out="${2:-dist/ChessTab.dmg}"
[ "$(uname -s)" = "Darwin" ] || { echo "HATA: DMG yalnızca macOS'ta oluşturulabilir." >&2; exit 1; }
[ -d "$app" ] || { echo "HATA: $app yok. Önce ./scripts/build-app.sh çalıştırın." >&2; exit 1; }
app="$(cd "$app" && pwd)"

env_dir="$(mktemp -d "${TMPDIR:-/tmp}/chesstab-dmg.XXXXXX")"
trap 'rm -rf "$env_dir"' EXIT
python3 -m venv "$env_dir"
"$env_dir/bin/pip" install --quiet --disable-pip-version-check "dmgbuild==1.6.5"

rm -f "$out"
"$env_dir/bin/dmgbuild" -s scripts/dmg-settings.py -D app="$app" -D root="$PWD" "ChessTab" "$out"
hdiutil verify -quiet "$out"
echo "Hazır: $out"
