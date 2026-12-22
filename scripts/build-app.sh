#!/usr/bin/env bash
# ChessTab.app paketini derler, simgesini çizer, imzalar ve arşivler.
# macOS ile gelen bash 3.2 ile uyumludur.
set -euo pipefail

readonly APP_NAME="ChessTab"
readonly BUNDLE_ID="com.chesstab.app"
readonly MIN_MACOS="14.0"

info() { printf '\033[1;33m•\033[0m %s\n' "$*"; }
fail() { printf '\033[1;31mHATA:\033[0m %s\n' "$*" >&2; exit 1; }

usage() {
    cat <<'YARDIM'
Kullanım: ./scripts/build-app.sh [seçenek]

  (seçeneksiz)   Apple silicon ve Intel için evrensel paket: dist/ChessTab.app, dist/ChessTab.zip
  --native       Yalnızca bu Mac'in mimarisi için derler (daha hızlı)
  --install      Bu Mac için derler, Uygulamalar klasörüne kurar ve açar
  --help         Bu yardımı gösterir
YARDIM
}

native=false
install=false
while [ $# -gt 0 ]; do
    case "$1" in
        --native) native=true ;;
        --install) install=true; native=true ;;
        -h | --help) usage; exit 0 ;;
        *) usage >&2; fail "Bilinmeyen seçenek: $1" ;;
    esac
    shift
done

cd "$(dirname "${BASH_SOURCE[0]}")/.."
root="$PWD"
dist="$root/dist"
app="$dist/$APP_NAME.app"
work=""
# Kurulum yarıda kalırsa Uygulamalar klasöründe geçici kopya bırakılmaz
staged=""
cleanup() {
    if [ -n "$work" ]; then rm -rf "$work"; fi
    if [ -n "$staged" ]; then rm -rf "$staged"; fi
}
trap cleanup EXIT

check_requirements() {
    [ "$(uname -s)" = "Darwin" ] || fail "Uygulama paketi yalnızca macOS'ta oluşturulabilir."
    # /usr/bin/swift araçlar kurulu olmasa da vardır; bu yüzden asıl denetim xcode-select ile yapılır.
    if ! xcode-select -p >/dev/null 2>&1 || ! xcrun --find swift >/dev/null 2>&1; then
        fail "Swift bulunamadı. Önce Apple'ın geliştirici araçlarını kurun: xcode-select --install"
    fi
}

read_version() {
    [ -f VERSION ] || fail "VERSION dosyası bulunamadı."
    version="$(tr -d '[:space:]' < VERSION)"
    [[ "$version" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]] || fail "VERSION 1.2.3 biçiminde olmalı (şu an: '$version')."
}

# build_arch <mimari>: derlenen ikiliyi $work/<mimari> olarak bırakır
build_arch() {
    local arch="$1" bin
    info "Derleniyor ($arch)..."
    swift build -c release --arch "$arch" --product "$APP_NAME" || return 1
    bin="$(swift build -c release --arch "$arch" --show-bin-path)" || return 1
    cp "$bin/$APP_NAME" "$work/$arch" || return 1
}

build_binary() {
    local host other
    # Rosetta altında çalışan kabuk da gerçek mimariyi görsün
    if [ "$(sysctl -n hw.optional.arm64 2>/dev/null || true)" = "1" ]; then
        host="arm64"; other="x86_64"
    else
        host="x86_64"; other="arm64"
    fi
    build_arch "$host" || fail "Derleme başarısız oldu. Swift 5.9 veya üstü gerekir; araçlar eskiyse Yazılım Güncelleme'den yenileyin."

    if [ "$native" = false ] && build_arch "$other"; then
        lipo -create "$work/$host" "$work/$other" -output "$work/$APP_NAME"
        return
    fi
    if [ "$native" = false ]; then
        # Yayımlanan paket sessizce tek mimariye düşmemeli
        [ "${CI:-}" != "true" ] || fail "$other derlemesi başarısız; evrensel paket oluşturulamadı."
        info "$other için derlenemedi; paket yalnızca $host Mac'lerde çalışacak."
    fi
    cp "$work/$host" "$work/$APP_NAME"
}

write_info_plist() {
    cat > "$1" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleDevelopmentRegion</key><string>tr</string>
    <key>CFBundleLocalizations</key><array><string>tr</string></array>
    <key>CFBundleInfoDictionaryVersion</key><string>6.0</string>
    <key>CFBundlePackageType</key><string>APPL</string>
    <key>CFBundleName</key><string>$APP_NAME</string>
    <key>CFBundleDisplayName</key><string>$APP_NAME</string>
    <key>CFBundleExecutable</key><string>$APP_NAME</string>
    <key>CFBundleIdentifier</key><string>$BUNDLE_ID</string>
    <key>CFBundleIconFile</key><string>AppIcon</string>
    <key>CFBundleShortVersionString</key><string>$version</string>
    <key>CFBundleVersion</key><string>$version</string>
    <key>LSMinimumSystemVersion</key><string>$MIN_MACOS</string>
    <key>LSApplicationCategoryType</key><string>public.app-category.board-games</string>
    <key>LSUIElement</key><true/>
    <key>NSPrincipalClass</key><string>NSApplication</string>
    <key>NSHighResolutionCapable</key><true/>
    <key>NSHumanReadableCopyright</key><string>ChessTab geliştiricileri</string>
</dict>
</plist>
PLIST
    plutil -lint -s "$1" || fail "Info.plist geçersiz."
}

assemble() {
    info "Paket hazırlanıyor (sürüm $version)..."
    mkdir -p "$dist"
    rm -rf "$app" "$dist/$APP_NAME.zip"
    mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
    cp "$work/$APP_NAME" "$app/Contents/MacOS/$APP_NAME"
    chmod 755 "$app/Contents/MacOS/$APP_NAME"
    printf 'APPL????' > "$app/Contents/PkgInfo"
    write_info_plist "$app/Contents/Info.plist"

    info "Simge çiziliyor..."
    swift scripts/make-icon.swift "$app/Contents/Resources/AppIcon.icns" || fail "Simge oluşturulamadı."

    # Geliştirici hesabı gerektirmeyen yerel (ad-hoc) imza
    codesign --force --sign - --identifier "$BUNDLE_ID" --timestamp=none "$app"
    codesign --verify --strict "$app" || fail "İmza doğrulanamadı."
    ditto -c -k --sequesterRsrc --keepParent "$app" "$dist/$APP_NAME.zip"
}

stop_running_app() {
    pgrep -u "$(id -u)" -x "$APP_NAME" >/dev/null || return 0
    info "Açık olan $APP_NAME kapatılıyor (oyun her hamlede kaydedilir)..."
    pkill -u "$(id -u)" -x "$APP_NAME" || true
    local tries=0
    while pgrep -u "$(id -u)" -x "$APP_NAME" >/dev/null; do
        tries=$((tries + 1))
        [ "$tries" -le 25 ] || fail "$APP_NAME kapatılamadı. Elle kapatıp yeniden deneyin."
        sleep 0.2
    done
}

install_app() {
    local folder="/Applications" target
    if [ ! -w "$folder" ]; then
        folder="$HOME/Applications"
        mkdir -p "$folder"
        info "/Applications klasörüne yazma izni yok; $folder kullanılacak."
    fi
    target="$folder/$APP_NAME.app"
    # Eskisi silinmeden önce yeni kopya aynı diskte hazır olsun
    staged="$folder/.$APP_NAME-yeni-$$.app"
    ditto "$app" "$staged"
    stop_running_app
    rm -rf "$target"
    mv "$staged" "$target"
    staged=""
    info "Kuruldu: $target"
    open "$target"
    info "$APP_NAME açıldı; ekranın üstündeki menü çubuğunda taş simgesini arayın."
}

check_requirements
read_version
work="$(mktemp -d "${TMPDIR:-/tmp}/chesstab.XXXXXX")"
build_binary
assemble
info "Hazır: $app ($(lipo -archs "$app/Contents/MacOS/$APP_NAME"))"
info "Arşiv: $dist/$APP_NAME.zip"
if [ "$install" = true ]; then install_app; fi
