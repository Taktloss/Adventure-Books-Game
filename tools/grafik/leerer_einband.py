#!/usr/bin/env python3
"""Leerer Einband für das geheime Buch: Rahmen und Ecken vom Totenkopf-Einband, die Mitte ist glattes Leder.
Aufruf in assets/textures: python3 ../../tools/grafik/leerer_einband.py   (braucht numpy und Pillow)"""
import numpy as np
from PIL import Image, ImageFilter

W, H = 1408, 1980
load = lambda name: np.asarray(Image.open(name).convert("RGB")).astype(float) / 255


def tile(name, zoom=1.0):
    image = Image.open(name).convert("RGB")
    side = int(1100 * zoom)
    image = np.asarray(image.resize((side, side), Image.LANCZOS)).astype(float) / 255
    image = np.concatenate([np.concatenate([image, image[:, ::-1]], 1), np.concatenate([image[::-1], image[::-1, ::-1]], 1)], 0)
    return np.tile(image, (2, 2, 1))[:H, :W]


y, x = np.mgrid[0:H, 0:W]
oval = np.hypot((x / W - 0.49) / 0.297, (y / H - 0.493) / 0.318)
noise = np.asarray(Image.open("noise.png").convert("L").resize((W, H), Image.BICUBIC)).astype(float) / 255 - 0.5
mask = np.clip((1.06 - oval + noise * 0.10) / 0.10, 0, 1)
mask = (mask * mask * (3 - 2 * mask))[..., None]

color, normal, hrm = load("cover_skull_albedo.jpg"), load("cover_skull_normal.png"), load("cover_skull_hrm.png")
metal = hrm[..., 2:] * (1 - mask)
ring = ((oval > 1.02) & (oval < 1.10) & (metal[..., 0] < 0.1))
light = color @ [0.35, 0.45, 0.2]
leather = tile("leather.jpg") @ [0.35, 0.45, 0.2]
leather = (leather - leather.mean()) / leather.std() * light[ring].std() * 0.28 + light[ring].mean() * (1.0 + noise * 0.5)
# Helligkeit der Umgebung in die Mitte ziehen, damit keine Naht bleibt (in Fließkomma, sonst entstehen Ringe)
def blur(data, radius):
    small = np.asarray(Image.fromarray(data.astype(np.float32)).resize((W // 8, H // 8), Image.BOX))
    reach = np.arange(-int(radius / 2), int(radius / 2) + 1)
    bell = np.exp(-0.5 * (reach / (radius / 8)) ** 2)
    for axis in (0, 1):
        small = np.apply_along_axis(lambda line: np.convolve(np.pad(line, len(reach) // 2, "edge"), bell / bell.sum(), "valid"), axis, small)
    return np.asarray(Image.fromarray(small.astype(np.float32)).resize((W, H), Image.BICUBIC))


around = blur(light * ring, 170) / np.maximum(blur(ring.astype(float), 170), 0.02)
leather *= np.clip(around / light[ring].mean(), 0.75, 1.35)
light = light[..., None] * (1 - mask) + leather[..., None] * mask
hide = np.clip(light, 0, 1) * np.array([1.42, 1.27, 1.08]) * 1.25  # ausgeblichen graubraun
warm = np.clip(metal / 0.5, 0, 1)
color = hide * (1 - warm) + color * warm
grain = tile("leather_normal.jpg")
grain[..., :2] = 0.5 + (grain[..., :2] - 0.5) * 0.5
normal = normal * (1 - mask) + grain * mask
flat = np.stack([np.full((H, W), np.median(hrm[ring][:, 0])), np.full((H, W), np.median(hrm[ring][:, 1])), np.zeros((H, W))], -1)
flat[..., 1] += (tile("leather_rough.jpg")[..., 0] - 0.5) * 0.2
hrm = hrm * (1 - mask) + flat * mask

save = lambda data: Image.fromarray((np.clip(data, 0, 1) * 255 + 0.5).astype(np.uint8))
save(color).save("cover_blank_albedo.jpg", quality=93)
save(normal).save("cover_blank_normal.png")
save(hrm).save("cover_blank_hrm.png")
spine = load("spine_skull.jpg")
save((spine @ [0.35, 0.45, 0.2])[..., None] * np.array([1.42, 1.27, 1.08]) * 1.25).save("spine_blank.jpg", quality=93)
