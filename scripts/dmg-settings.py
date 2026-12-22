# dmgbuild ayarları: Finder otomasyonu gerektirmeden pencere düzenini yazar.
# Kullanım: scripts/make-dmg.sh (app ve kök yolu -D ile gelir)
import os

app = defines["app"]  # noqa: F821
root = defines["root"]  # noqa: F821
name = os.path.basename(app)

format = "UDZO"
filesystem = "HFS+"
files = [app]
symlinks = {"Uygulamalar": "/Applications"}
# hide_extensions kullanılmaz: pakete FinderInfo yazar ve kod imzasını bozar.
icon = os.path.join(app, "Contents/Resources/AppIcon.icns")
background = os.path.join(root, "Resources/dmg/arka-plan.png")
window_rect = ((200, 160), (640, 420))
default_view = "icon-view"
show_status_bar = show_tab_view = show_toolbar = show_pathbar = show_sidebar = False
icon_size = 112
text_size = 13
icon_locations = {name: (180, 210), "Uygulamalar": (460, 210)}
