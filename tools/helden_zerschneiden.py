"""Zerschneidet das ausgearbeitete Heldenblatt (docs/entwurf/helden_prompt.md) in Porträts 640x640 (Tinte + Deckkraft).
Aufruf: python3 helden_zerschneiden.py <bild> <zielordner>"""
import sys
import numpy as np
from PIL import Image

NAMES = "wanderer gravedigger mapmaker bookbinder traveller dwarf elf wizard knight rogue half_orc bard".split()
INK = np.array([38, 24, 14.])
SIZE = 640

sheet = Image.open(sys.argv[1]).convert("RGB")
s = sheet.width / 2240
for i, name in enumerate(NAMES):
    x, y = 50 + i % 4 * 547, 40 + i // 4 * 548  # Raster aus tools/grafik/helden_skizzen.py
    box = [round(v * s) for v in (x - 12, y - 12, x + 512, y + 512)]
    a = np.asarray(sheet.crop(box).resize((SIZE, SIZE), Image.LANCZOS), float)
    k = 14
    paper = np.median(np.concatenate([c.reshape(-1, 3) for c in (a[:k, :k], a[:k, -k:], a[-k:, :k], a[-k:, -k:])]), axis=0)
    alpha = np.clip((((paper - a) / (paper - INK)).mean(2) - .10) / .87, 0, 1)
    edge = np.minimum(np.arange(SIZE), SIZE - 1 - np.arange(SIZE))
    alpha *= np.clip(np.minimum(edge[:, None], edge[None, :]) / 8, 0, 1)
    out = np.dstack([np.full((SIZE, SIZE, 3), INK), alpha * 255]).round().astype("uint8")
    Image.fromarray(out, "RGBA").save(f"{sys.argv[2]}/{name}.png", optimize=True)
    print(name, paper.round(), "Rand %.3f" % max(alpha[9:12].mean(), alpha[-12:-9].mean(), alpha[:, 9:12].mean(), alpha[:, -12:-9].mean()))
