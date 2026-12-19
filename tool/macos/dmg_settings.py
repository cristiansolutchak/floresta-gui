# dmgbuild settings for Floresta's .dmg (tool/package_macos.sh runs it).
#
# The window shows the app on the left and Applications on the right, over
# tool/macos/dmg-background@2x.png, which draws the arrow and the title.
# The icon positions match the background (dmgAppIcon and
# dmgApplicationsIcon in test/readme_screenshots_test.dart, which renders
# it), so change both together.
#
# Defines (dmgbuild -D): app (the signed Floresta.app), background (a .tiff
# with the 1x and 2x images), icon (the volume icon, optional).
import os.path

app = defines["app"]  # noqa: F821 (provided by dmgbuild)
name = os.path.basename(app)

format = "UDZO"
filesystem = "HFS+"
files = [app]
symlinks = {"Applications": "/Applications"}
# No hide_extensions: it sets Finder info on the bundle, which breaks
# `codesign --verify --strict`. Finder hides ".app" by default anyway.
icon = defines.get("icon") or None  # noqa: F821

background = defines["background"]  # noqa: F821
window_rect = ((200, 140), (660, 420))
default_view = "icon-view"
show_status_bar = False
show_tab_view = False
show_toolbar = False
show_pathbar = False
show_sidebar = False
show_icon_preview = False

icon_size = 128
text_size = 13
arrange_by = None
icon_locations = {
    name: (170, 205),
    "Applications": (490, 205),
}
