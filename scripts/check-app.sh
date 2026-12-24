#!/usr/bin/env bash
# Paketlenmiş uygulamayı denetler: imza, mimariler, en düşük macOS sürümü ve gerçekten açılıp açık kaldığı.
# Kullanım: ./scripts/check-app.sh dist/ChessTab.app
set -euo pipefail

readonly NAME="ChessTab" BUNDLE_ID="com.chesstab.app" MIN_MACOS="14.0" SECONDS_ALIVE=10

fail() { printf '%sHATA: %s\n' "${GITHUB_ACTIONS:+::error::}" "$*" >&2; exit 1; }
running() { pgrep -u "$(id -u)" -x "$NAME"; }

app="${1:?Kullanım: ./scripts/check-app.sh <uygulama>}"
binary="$app/Contents/MacOS/$NAME"
[ -x "$binary" ] || fail "$app bir ChessTab paketi değil."

codesign --verify --deep --strict --verbose=2 "$app" || fail "İmza geçersiz."
for arch in arm64 x86_64; do
    lipo "$binary" -verify_arch "$arch" || fail "$arch mimarisi yok."
    minimum="$(xcrun vtool -arch "$arch" -show-build "$binary" | awk '$1 == "minos" { print $2 }')"
    [ "$minimum" = "$MIN_MACOS" ] || fail "$arch için en düşük macOS $MIN_MACOS olmalı, bulunan: ${minimum:-yok}."
done

if running >/dev/null; then fail "$NAME zaten açık; önce kapat."; fi
# İlk açılışta panel kendiliğinden gösterilir. Intel sanal makinelerde Metal olmadığından panel çizilmeden denenir.
defaults write "$BUNDLE_ID" hasLaunched -bool true
open "$app" || fail "Uygulama açılamadı."
for _ in $(seq "$SECONDS_ALIVE"); do
    sleep 1
    if pid="$(running)"; then started=true; elif [ "${started:-false}" = true ]; then break; fi
done
if ! pid="$(running)"; then
    # Swift'in son sözü yalnız doğrudan çalıştırınca görünür; çökme raporu da birkaç saniye gecikir.
    "$binary" & direct=$!
    sleep 5
    if kill "$direct" 2>/dev/null; then echo "Doğrudan çalıştırınca açık kaldı."; else wait "$direct" || echo "Çıkış kodu: $?"; fi
    for _ in $(seq 20); do
        if compgen -G "$HOME/Library/Logs/DiagnosticReports/$NAME*" >/dev/null; then break; fi
        sleep 1
    done
    cat "$HOME/Library/Logs/DiagnosticReports/$NAME"* 2>/dev/null | cut -c1-400 | head -260 || true
    fail "Uygulama açıldıktan sonra kapandı."
fi
kill $pid
printf 'Uygulama açıldı ve %s saniye açık kaldı.\n' "$SECONDS_ALIVE"
