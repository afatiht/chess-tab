#!/usr/bin/env bash
# Bir sürümün notlarını kurulum bölümüyle birlikte yazar: ./scripts/release-notes.sh 1.3.0
# İlk satır uygulamadaki güncelleme şeridinde görünür; kısa, düz bir cümle olmalıdır.
set -euo pipefail

readonly MAX_SUMMARY=80

fail() { printf '%sHATA: %s\n' "${GITHUB_ACTIONS:+::error::}" "$*" >&2; exit 1; }

version="${1:?Kullanım: ./scripts/release-notes.sh <sürüm>}"
cd "$(dirname "${BASH_SOURCE[0]}")/../surum-notlari"
[ -s "$version.md" ] || fail "surum-notlari/$version.md yok; önce sürüm notlarını yaz."

IFS= read -r summary < "$version.md" || true
case "$summary" in
    "" | "#"* | "-"* | "*"*) fail "surum-notlari/$version.md kısa bir özet cümlesiyle başlamalı." ;;
esac
# Yerel ayardan bağımsız karakter sayısı: UTF-8 devam baytları sayılmaz
length="$(printf '%s' "$summary" | LC_ALL=C tr -d '\200-\277' | wc -c)"
[ "$length" -le "$MAX_SUMMARY" ] || fail "surum-notlari/$version.md özeti $((length)) karakter; en çok $MAX_SUMMARY olmalı."

cat "$version.md"
printf '\n'
cat kurulum.md
