# dmgbuild creates the Finder layout without saving the packager's home directory.
import os

stage = defines["stage"]
files = [os.path.join(stage, "F75.app"), os.path.join(stage, ".LICENSE")]
symlinks = {"Applications": "/Applications"}
icon = "build/F75.app/Contents/Resources/AppIcon.icns"
background = "build/Installer.png"
window_rect = ((200, 180), (580, 324))
icon_size = 108
icon_locations = {"F75.app": (148, 172), "Applications": (432, 172)}
format = "UDZO"
