#!/usr/bin/env bash
# ChessTab.app'ten sürükle-bırak kurulumlu DMG üretir.
# Kullanım: ./scripts/make-dmg.sh [ChessTab.app] [çıktı.dmg]
#
# Pencere düzenini Finder'ın kendisi yazar: .DS_Store'u elle üreten araçların
# (dmgbuild) arka planı yeni macOS sürümlerinde görünmüyor. Bu yüzden oturum
# açılmış bir masaüstü ve ilk seferde Finder'ı denetleme izni gerekir.
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")/.."
app="${1:-dist/ChessTab.app}"
out="${2:-dist/ChessTab.dmg}"
volume="ChessTab"
mount="/Volumes/$volume"

fail() { echo "HATA: $*" >&2; exit 1; }
[ "$(uname -s)" = "Darwin" ] || fail "DMG yalnızca macOS'ta oluşturulabilir."
[ -d "$app" ] || fail "$app yok. Önce ./scripts/build-app.sh çalıştırın."
[ ! -e "$mount" ] || fail "$mount zaten bağlı. Önce Finder'dan çıkarın."

work="$(mktemp -d "${TMPDIR:-/tmp}/chesstab-dmg.XXXXXX")"
attached=0
detach() {
  local i
  for i in 1 2 3 4 5; do
    if hdiutil detach -quiet "$mount" 2>/dev/null; then attached=0; return 0; fi
    sleep 2
  done
  hdiutil detach -quiet -force "$mount" && attached=0
}
cleanup() {
  [ "$attached" = 0 ] || detach || true
  rm -rf "$work"
}
trap cleanup EXIT

root="$work/icerik"
mkdir -p "$root/.background"
ditto "$app" "$root/ChessTab.app"
ln -s /Applications "$root/Uygulamalar"
tiffutil -cathidpicheck Resources/dmg/arka-plan.png Resources/dmg/arka-plan@2x.png \
  -out "$root/.background/arka-plan.tiff" 2>/dev/null

# Pencere yüksekliği: 420 noktalık resim + 28 noktalık başlık çubuğu
cat > "$work/duzen.applescript" <<'A'
tell application "Finder"
  tell disk "ChessTab"
    open
    set w to container window
    set current view of w to icon view
    set toolbar visible of w to false
    set statusbar visible of w to false
    set the bounds of w to {200, 160, 840, 608}
    set o to the icon view options of w
    set arrangement of o to not arranged
    set icon size of o to 112
    set text size of o to 13
    set background picture of o to file ".background:arka-plan.tiff"
    set position of item "ChessTab.app" of w to {180, 210}
    set position of item "Uygulamalar" of w to {460, 210}
    update without registering applications
    delay 3
    close
  end tell
end tell
A

hdiutil create -quiet -volname "$volume" -srcfolder "$root" -fs HFS+ -format UDRW "$work/yazilir.dmg"
hdiutil attach -quiet -noautoopen "$work/yazilir.dmg"
attached=1

ready=0
for attempt in 1 2 3; do
  sleep 3
  # Finder yanıt vermezse takılıp kalmasın
  if perl -e 'alarm 60; exec @ARGV' osascript "$work/duzen.applescript" >/dev/null; then
    for _ in 1 2 3 4 5 6 7 8 9 10; do
      if grep -aq backgroundImageAlias "$mount/.DS_Store" 2>/dev/null; then ready=1; break; fi
      sleep 1
    done
  fi
  [ "$ready" = 0 ] || break
  echo "Pencere düzeni yazılamadı (deneme $attempt)." >&2
done
[ "$ready" = 1 ] || fail "Finder pencere düzenini yazamadı. Sistem Ayarları > Gizlilik ve Güvenlik > Otomasyon iznini denetleyin."

codesign --verify --deep --strict "$mount/ChessTab.app" || fail "DMG içindeki uygulamanın imzası bozuk."
rm -rf "$mount/.fseventsd" "$mount/.Trashes"
sync
detach || fail "$mount çıkarılamadı."

rm -f "$out"
hdiutil convert -quiet "$work/yazilir.dmg" -format UDZO -imagekey zlib-level=9 -o "$out"
hdiutil verify -quiet "$out"
echo "Hazır: $out"
