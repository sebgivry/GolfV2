#!/usr/bin/env python3
"""Images de fond des menus : captures de fond.gd -> assets/menu/fond_*.jpg (JPEG, 1080 x 2160).
python3 tools/menu/fond.py prefixe nom [nom ...]"""
import sys

from PIL import Image

for nom in sys.argv[2:]:
    im = Image.open(f"{sys.argv[1]}_{nom}.png").convert("RGB")
    im.save(f"assets/menu/fond_{nom}.jpg", quality=88)
