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
# İlk açılışta panel kendiliğinden gösterilir; denetim onu açtırmaz.
defaults write "$BUNDLE_ID" hasLaunched -bool true
open "$app" || fail "Uygulama açılamadı."
for _ in $(seq "$SECONDS_ALIVE"); do
    sleep 1
    if pid="$(running)"; then started=true; elif [ "${started:-false}" = true ]; then break; fi
done
if ! pid="$(running)"; then
    # Son söz yalnız doğrudan çalıştırınca görünür.
    words="$(mktemp)"
    "$binary" 2>"$words" & direct=$!
    sleep 5
    if kill "$direct" 2>/dev/null; then echo "Doğrudan çalıştırınca açık kaldı."; else wait "$direct" || echo "Çıkış kodu: $?"; fi
    cat "$words"
    # GitHub'ın Intel makinelerinde Metal aygıtı yoktur; çizime kadar gelen uygulamayı macOS kapatır. Başka her neden hatadır.
    if [ "$(uname -m)" = x86_64 ] && [ "$(sysctl -n kern.hv_vmm_present)" = 1 ] \
        && grep -q "MTLLoader.*Target device architecture is nil" "$words"; then
        printf '%sUygulama başladı ama bu sanal makinede ekran kartı yok; açık kaldığı burada denenemedi.\n' "${GITHUB_ACTIONS:+::warning::}"
        exit 0
    fi
    for _ in $(seq 20); do # Çökme raporu birkaç saniye gecikir
        if compgen -G "$HOME/Library/Logs/DiagnosticReports/$NAME*" >/dev/null; then break; fi
        sleep 1
    done
    cat "$HOME/Library/Logs/DiagnosticReports/$NAME"* 2>/dev/null | cut -c1-4000 | sed -n 1,80p || true
    fail "Uygulama açıldıktan sonra kapandı."
fi
kill $pid
printf 'Uygulama açıldı ve %s saniye açık kaldı.\n' "$SECONDS_ALIVE"
