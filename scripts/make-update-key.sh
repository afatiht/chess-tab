#!/usr/bin/env bash
# Güncellemeleri imzalayacak anahtarı üretir. Deponun sahibi, kendi Mac'inde yalnız bir kez çalıştırır.
# Gizli anahtar GitHub'a UPDATE_SIGNING_KEY sırrı olarak ve deponun dışında bir dosyaya yazılır, ekrana basılmaz.
# Kaynağa yalnız açık anahtar girer.
set -euo pipefail

info() { printf '\033[1;33m•\033[0m %s\n' "$*"; }
fail() { printf '\033[1;31mHATA:\033[0m %s\n' "$*" >&2; exit 1; }

cd "$(dirname "${BASH_SOURCE[0]}")/.."
readonly SOURCE="Sources/ChessPlay/UpdateKey.swift"
readonly SECRET="UPDATE_SIGNING_KEY"
readonly KEY_FILE="$HOME/ChessTab-guncelleme-anahtari.txt"

[ "$(uname -s)" = "Darwin" ] || fail "Bu betik CryptoKit kullanır; macOS'ta çalıştır."
# Kurulu uygulamalar yalnız içlerindeki anahtara güvenir; sonradan değiştirilirse güncelleme alamazlar.
grep -q 'publicKey = ""' "$SOURCE" || fail "$SOURCE içinde zaten bir anahtar var; değiştirilirse kurulu uygulamalar güncellenemez."
[ ! -e "$KEY_FILE" ] || fail "$KEY_FILE zaten var. Önceki denemeden kaldıysa ve hiç kullanılmadıysa silip yeniden dene."

umask 077
public="$(swift scripts/update-key.swift new "$KEY_FILE")"
[[ "$public" =~ ^[A-Za-z0-9+/]{43}=$ ]] || fail "Anahtar üretilemedi."

if command -v gh >/dev/null 2>&1 && gh secret set "$SECRET" < "$KEY_FILE"; then
    info "Gizli anahtar GitHub'a $SECRET adıyla kaydedildi."
else
    info "Gizli anahtar GitHub'a kaydedilemedi. Elle ekle: depo > Settings > Secrets and variables > Actions > New repository secret"
    info "  Ad: $SECRET, değer: $KEY_FILE dosyasının içeriği (kopyalamak için: pbcopy < \"$KEY_FILE\")"
fi

sed "s|publicKey = \"\"|publicKey = \"$public\"|" "$SOURCE" > "$SOURCE.yeni"
cat "$SOURCE.yeni" > "$SOURCE"
rm "$SOURCE.yeni"
info "Açık anahtar $SOURCE dosyasına yazıldı; bu değişikliği commit'le."
info "$KEY_FILE dosyasını çevrimdışı bir yere (parola yöneticisi, USB bellek) yedekle, sonra buradan sil."
info "Anahtar kaybolursa kurulu uygulamalar bir daha güncellenemez; çalınırsa başkası güncelleme imzalayabilir."
