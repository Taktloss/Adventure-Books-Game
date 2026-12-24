#!/usr/bin/env python3
"""Erzeugt die Holzschnitt-Initialen (Tinte auf transparentem Grund).

Aufruf:  python3 generate.py [-o Zielordner] [Buchstaben]      (braucht numpy und Pillow)

Das Flechtwerk ist echt: Um den Buchstaben wird ein Gitter gelegt, und aus jeder Gitterkante
entsteht eine Kreuzung (Mercats Verfahren). Dadurch laufen die Bänder geschlossen durch und
gehen streng abwechselnd über- und untereinander. Jeder Buchstabe hat seinen festen Zufall.
"""
import argparse
import math
import pathlib
from multiprocessing import Pool

import numpy as np
from PIL import Image, ImageDraw, ImageFilter, ImageFont

LETTERS = "ABCDEFGHIJKLMNOPQRSTUVWXYZÄÖÜ0123456789"
HERE = pathlib.Path(__file__).resolve().parent
FONT = str(HERE.parent / "fonts" / "AlegreyaSC-Medium.ttf")  # nur Vorlage für die Buchstabenform
INK = (46, 28, 16)
BAND_TONE = 0.2      # Bänder etwas dunkler als der Buchstabe, damit er heraussticht
OUT = 768            # Kantenlänge der fertigen Bilder
N = OUT * 2          # Arbeitsauflösung

# Alle Maße als Anteil der Kantenlänge.
RULE = 0.017         # kräftige Außenlinie
FIELD = 0.046        # Beginn des dunklen Feldes (dazwischen heller Raum)
LETTER_BOX = (0.105, 0.112, 0.895, 0.888)
SLIM = 0.024         # so viel wird waagerecht je Seite abgetragen: schlanke Stämme, breite Serifen
FLARE = 0.08         # Ausrundung der Serifen
HALO = 0.02          # dunkler Rand um den Buchstaben
BAND = 0.031         # Breite der Bänder
CONTOUR = 0.0095     # dunkle Kontur der Bänder
GRID = (0.135, 0.147, 0.159, 0.171)


def file_name(letter):
    return {"Ä": "Ae", "Ö": "Oe", "Ü": "Ue"}.get(letter, letter) + ".png"


# --- Rasterhilfen -----------------------------------------------------------------------------

def distance(inside, limit):
    """Abstand jedes Pixels zur Menge inside, gedeckelt bei limit (exakt, zeilenweise)."""
    column = np.where(inside, 0.0, 1e4).astype(np.float32)
    for y in range(1, len(column)):
        column[y] = np.minimum(column[y], column[y - 1] + 1)
    for y in range(len(column) - 2, -1, -1):
        column[y] = np.minimum(column[y], column[y + 1] + 1)
    square = column ** 2
    best = square.copy()
    for k in range(1, limit + 1):
        best[:, k:] = np.minimum(best[:, k:], square[:, :-k] + k * k)
        best[:, :-k] = np.minimum(best[:, :-k], square[:, k:] + k * k)
    return np.minimum(np.sqrt(best), limit)


def smooth_noise(rng, cells, size=N):
    """Weiches Rauschen mit Mittel 0 und Streuung 1."""
    small = Image.fromarray(rng.standard_normal((cells, cells)).astype(np.float32))
    out = np.asarray(small.resize((size, size), Image.BICUBIC))
    return (out - out.mean()) / out.std()


def blur(mask, radius):
    return np.asarray(Image.fromarray((np.clip(mask, 0, 1) * 255).astype(np.uint8)).filter(
        ImageFilter.GaussianBlur(radius)), dtype=np.float32) / 255


# --- Buchstabe --------------------------------------------------------------------------------

UMLAUTS = {"Ä": "A", "Ö": "O", "Ü": "U"}


def letter_mask(letter):
    """Fläche des Buchstabens. Umlautpunkte werden als Rauten frei darübergesetzt."""
    if letter not in UMLAUTS:
        return glyph_mask(letter, LETTER_BOX)
    x0, y0, x1, y1 = LETTER_BOX
    mask = glyph_mask(UMLAUTS[letter], (x0, y0 + 0.155, x1, y1))
    y, x = np.mgrid[0:N, 0:N].astype(np.float32) / N
    for side in (-1, 1):
        mask |= np.abs(x - 0.5 - side * 0.135) + np.abs(y - y0 - 0.055) < 0.062
    return mask


def glyph_mask(letter, frame):
    font = ImageFont.truetype(FONT, 1200)
    # Versalziffern statt Mediävalziffern, sofern Pillow OpenType-Merkmale kann.
    options = {}
    if letter.isdigit():
        try:
            font.getbbox(letter, features=["lnum"])
            options = {"features": ["lnum"]}
        except (KeyError, ImportError):
            pass
    left, top, right, bottom = font.getbbox(letter, **options)
    glyph = Image.new("L", (right - left, bottom - top), 0)
    ImageDraw.Draw(glyph).text((-left, -top), letter, font=font, fill=255, **options)
    glyph = glyph.crop(glyph.getbbox())
    x0, y0, x1, y1 = (v * N for v in frame)
    height = y1 - y0
    width = glyph.width * height / glyph.height
    width = max(width * 1.1, (0.62 if letter in "IJ1" else 0.72) * height)
    width = min(width, x1 - x0) + 2 * SLIM * N
    glyph = glyph.resize((int(width), int(height)), Image.LANCZOS)
    canvas = Image.new("L", (N, N), 0)
    canvas.paste(glyph, (int((N - width) / 2), int(y0)))
    mask = np.asarray(canvas) > 127
    slim = int(SLIM * N)
    flat = int(SLIM * 0.4 * N)
    solid = np.cumsum(np.pad(mask, ((flat + 1, flat), (0, 0))), axis=0, dtype=np.int32)
    mask = solid[2 * flat + 1:] - solid[:-2 * flat - 1] == 2 * flat + 1
    solid = np.cumsum(np.pad(mask, ((0, 0), (slim + 1, slim))), axis=1, dtype=np.int32)
    mask = solid[:, 2 * slim + 1:] - solid[:, :-2 * slim - 1] == 2 * slim + 1
    # Schließen: hohle Winkel runden sich aus, die Serifen laufen geschwungen in den Stamm.
    # Geschlossene Punzen (A, B, D …) nur wenig, sonst wachsen sie zu.
    coarse = ~mask[4::8, 4::8]
    inner = np.zeros_like(coarse)
    for part in components(coarse):
        if not part[0, 0]:
            inner |= part
    inner = np.kron(inner, np.ones((8, 8), bool))
    inner = distance(inner, 20) < 18
    return mask | (closed(mask, FLARE) & ~inner) | (closed(mask, FLARE * 0.35) & inner)


def closed(mask, radius):
    r = int(radius * N)
    return distance(distance(mask, r + 2) > r, r + 2) > r


# --- Gitter -----------------------------------------------------------------------------------

def components(free):
    """Zusammenhängende Teilflächen einer groben Maske."""
    label = np.zeros(free.shape, int)
    count = 0
    for start in zip(*np.nonzero(free)):
        if label[start]:
            continue
        count += 1
        stack = [start]
        label[start] = count
        while stack:
            y, x = stack.pop()
            for a, b in ((y + 1, x), (y - 1, x), (y, x + 1), (y, x - 1)):
                if 0 <= a < free.shape[0] and 0 <= b < free.shape[1] and free[a, b] and not label[a, b]:
                    label[a, b] = count
                    stack.append((a, b))
    return [label == i for i in range(1, count + 1)]


class Room:
    """Freie Fläche um den Buchstaben mit Abstand zum nächsten Rand (Anteile der Kantenlänge)."""

    def __init__(self, blocked):
        self.d = distance(blocked, int(0.2 * N)) / N

    def at(self, p):
        x, y = (min(max(int(v * N), 0), N - 1) for v in p)
        return self.d[y, x]


def lattice(room, area, coarse, rng, grids=GRID):
    """Bestes Quadratgitter für eine Teilfläche: viele Knoten, gute Abdeckung."""
    inset = BAND * 1.15
    ys, xs = np.nonzero(area)
    cells = np.stack([(xs + 0.5) * coarse, (ys + 0.5) * coarse], 1)
    lo, hi = cells.min(0), cells.max(0)
    best = None
    for g in grids:
        for ox in np.arange(0, 1, 0.125):
            for oy in np.arange(0, 1, 0.125):
                nodes = {}
                for i in range(int((hi[0] - lo[0]) / g) + 2):
                    for j in range(int((hi[1] - lo[1]) / g) + 2):
                        p = np.array([lo[0] + (i + ox) * g, lo[1] + (j + oy) * g])
                        if (p >= 1).any():
                            continue
                        cell = (p / coarse).astype(int)
                        if area[cell[1], cell[0]] and room.at(p) > inset:
                            nodes[i, j] = p
                if not nodes:
                    continue
                edges = [((i, j), n) for i, j in nodes for n in ((i + 1, j), (i, j + 1))
                         if n in nodes and all(room.at(nodes[i, j] * (1 - t) + nodes[n] * t) > inset * 0.8
                                               for t in (0.25, 0.5, 0.75))]
                points = np.array(list(nodes.values()))
                gap = np.sqrt(((cells[::3, None] - points[None]) ** 2).sum(2)).min(1)
                score = 6 * len(edges) * g - 9 * gap.mean() / g + rng.uniform(0, 0.9)
                if edges and (best is None or score > best[0]):
                    best = (score, nodes, edges, g)
    if best is None:
        return None
    _, nodes, edges, g = best
    # Knoten zum Schwerpunkt ihrer Umgebung schieben: das Gitter schmiegt sich an die Form.
    names = list(nodes)
    points = np.array([nodes[n] for n in names])
    for _ in range(6):
        owner = ((cells[:, None] - points[None]) ** 2).sum(2).argmin(1)
        for k in range(len(points)):
            mine = cells[owner == k]
            if len(mine):
                moved = points[k] + np.clip(mine.mean(0) - points[k], -0.25 * g, 0.25 * g) * 0.45
                if room.at(moved) > inset:
                    points[k] = moved
    index = {n: k for k, n in enumerate(names)}
    links = [(index[a], index[b]) for a, b in edges]
    # Einzelne Kanten weglassen: Bänder biegen dort ab, jedes Muster wird eigen.
    for link in [links[k] for k in rng.permutation(len(links))[:len(links) // 7]]:
        rest = [l for l in links if l != link]
        if all(sum(v in l for l in rest) >= 2 for v in link):
            links = rest
    return points, links, g


def collisions(pieces):
    """Wie viele Bandpunkte abseits der Kreuzungen ein anderes Bandstück berühren."""
    spots, owner = [], []
    for k, piece in enumerate(pieces):
        line = resample(piece, 0.006)[0]
        away = np.minimum(np.hypot(*(line - line[0]).T), np.hypot(*(line - line[-1]).T)) > BAND * 1.5
        spots.append(line[away])
        owner += [k] * int(away.sum())
    spots, owner = np.concatenate(spots), np.array(owner)
    if not len(spots):
        return 0
    near = np.sqrt(((spots[:, None] - spots[None]) ** 2).sum(2)) < BAND + CONTOUR
    return int((near & (owner[:, None] != owner[None])).sum())


# --- Flechtwerk -------------------------------------------------------------------------------

def bezier(a, da, b, db, steps=22):
    t = np.linspace(0, 1, steps)[:, None]
    p, q = a + da, b - db
    return (1 - t) ** 3 * a + 3 * (1 - t) ** 2 * t * p + 3 * (1 - t) * t ** 2 * q + t ** 3 * b


def unit(v):
    return v / (np.hypot(*v) + 1e-9)


def turn(v):
    return np.array([-v[1], v[0]])


def weave(room, points, links, g):
    """Bandstücke zwischen je zwei Kreuzungen. Jedes beginnt oben liegend und endet unten."""
    around = {k: [] for k in range(len(points))}
    for a, b in links:
        around[a].append(b)
        around[b].append(a)
    pieces = []
    for v, others in around.items():
        others.sort(key=lambda o: math.atan2(*(points[o] - points[v])[::-1]))
        for k, first in enumerate(others):
            second = others[(k + 1) % len(others)]
            d1, d2 = unit(points[first] - points[v]), unit(points[second] - points[v])
            m1, m2 = (points[v] + points[first]) / 2, (points[v] + points[second]) / 2
            t1, t2 = unit(-d1 + turn(d1)), unit(d2 + turn(d2))
            angle = (math.atan2(d2[1], d2[0]) - math.atan2(d1[1], d1[0])) % (2 * math.pi)
            if len(others) == 1:
                angle = 2 * math.pi
            if angle < math.radians(140):
                k0 = 0.42 * np.hypot(*(m2 - m1))
                pieces.append(bezier(m1, t1 * k0, m2, t2 * k0))
                continue
            # Außen herum: über einen oder mehrere Bögen, die sich an den Rand der Fläche legen.
            steps = max(1, round(angle / math.radians(105)))
            path, tangents = [m1], [t1]
            for s in range(1, steps + 1):
                phi = math.atan2(d1[1], d1[0]) + angle * s / (steps + 1)
                ray = np.array([math.cos(phi), math.sin(phi)])
                reach = 0.2 * g
                while reach < 0.62 * g and room.at(points[v] + ray * (reach + 0.004)) > BAND * 0.5 + CONTOUR * 0.6:
                    reach += 0.004
                path.append(points[v] + ray * reach)
                tangents.append(turn(ray))
            path.append(m2)
            tangents.append(t2)
            line = []
            for i in range(len(path) - 1):
                k0 = 0.40 * np.hypot(*(path[i + 1] - path[i]))
                line.append(bezier(path[i], tangents[i] * k0, path[i + 1], tangents[i + 1] * k0))
            pieces.append(np.concatenate([line[0]] + [l[1:] for l in line[1:]]))
    return pieces


def resample(line, step=0.004):
    length = np.concatenate([[0], np.cumsum(np.hypot(*np.diff(line, axis=0).T))])
    s = np.linspace(0, length[-1], max(3, int(length[-1] / step)))
    return np.stack([np.interp(s, length, line[:, 0]), np.interp(s, length, line[:, 1])], 1), length[-1]


def normals(line):
    t = np.gradient(line, axis=0)
    t /= np.hypot(*t.T)[:, None] + 1e-9
    return np.stack([-t[:, 1], t[:, 0]], 1)


class Block:
    """Der Druckstock: weiß = weggeschnitten (Papier), schwarz = druckt."""

    def __init__(self, light):
        self.image = Image.fromarray((light * 255).astype(np.uint8))
        self.draw = ImageDraw.Draw(self.image)

    def ribbon(self, line, half, value):
        """Fläche um eine Linie; half darf je Punkt verschieden sein."""
        half = np.broadcast_to(half, len(line))[:, None]
        offset = normals(line) * half
        left, right = (line + offset) * N, (line - offset) * N
        for i in range(len(line) - 1):
            self.draw.polygon([tuple(left[i]), tuple(left[i + 1]), tuple(right[i + 1]), tuple(right[i])], fill=value)

    def cut(self, line, width, value):
        """Einzelner Stichelschnitt: spitz auslaufend."""
        taper = np.sin(np.linspace(0, math.pi, len(line))) ** 0.6
        self.ribbon(line, np.maximum(width * taper, 0.0006), value)


def draw_bands(block, pieces, rng):
    lines = [resample(p) for p in pieces]
    half = BAND / 2
    for line, _ in lines:
        block.ribbon(line, half + CONTOUR, 0)
    for line, _ in lines:
        block.ribbon(line, half, 255)
    # Schatten: Kerblinien dort, wo das Band unter ein anderes taucht, und eine Linie an der Schattenseite.
    light = unit(np.array([-0.6, -1.0]))
    for line, length in lines:
        n = normals(line)
        for offset in (-0.27, 0.0, 0.27):
            reach = rng.uniform(0.55, 1.15) * BAND * (1.25 if offset else 0.8)
            count = int(min(0.45, (half + CONTOUR + reach) / length) * len(line))
            if count > 4:
                block.cut((line + n * offset * BAND)[-count:], 0.0024, 0)
        side = np.where((n @ light)[:, None] < 0, 1.0, -1.0)
        for start in np.arange(0.1, 0.8, 0.3):
            a, b = int((start + rng.uniform(0, 0.08)) * len(line)), int((start + rng.uniform(0.2, 0.3)) * len(line))
            if b - a > 5 and np.ptp(side[a:b]) == 0:
                block.cut(line[a:b] + (n * side)[a:b] * BAND * 0.27, 0.0021, 0)
    # Kreuzungen: das obere Band (Anfang jedes Stücks) noch einmal darüberlegen.
    starts = {}
    for line, _ in lines:
        starts.setdefault(tuple(np.round(line[0], 5)), []).append(line)
    for pair in starts.values():
        reach = (half + CONTOUR) * 1.25
        parts = [l[: max(3, int(reach / 0.004) + 1)] for l in pair]
        over = np.concatenate([parts[0][::-1], parts[1][1:]]) if len(parts) == 2 else parts[0]
        block.ribbon(over[1:-1], half + CONTOUR, 0)
        block.ribbon(over, half, 255)
        n = normals(over)
        block.cut((over + n * BAND * 0.27 * (1 if (n[len(n) // 2] @ light) < 0 else -1))[1:-1], 0.0019, 0)


# --- Gesamtbild -------------------------------------------------------------------------------

def knotwork(block, room, rng, **_):
    """Flechtwerk: die Verzierung der gewöhnlichen Initialen."""
    grid_step = 10
    free = room.d[grid_step // 2::grid_step, grid_step // 2::grid_step] > BAND * 0.55
    pieces = []
    for area in components(free):
        # Mehrere Entwürfe; der mit den saubersten Kreuzungen gewinnt.
        drafts = []
        for _ in range(7 if area.sum() >= 6 else 0):
            found = lattice(room, area, grid_step / N, rng) or lattice(room, area, grid_step / N, rng, (0.105, 0.12))
            if found:
                draft = weave(room, *found)
                drafts.append((collisions(draft) - 0.4 * len(draft), len(drafts), draft))
        if drafts:
            pieces += min(drafts)[2]
    draw_bands(block, pieces, rng)


def make(letter, ornament=knotwork, overlay=None):
    rng = np.random.default_rng(ord(letter) * 7919)
    y, x = np.mgrid[0:N, 0:N].astype(np.float32) / N
    letter_area = letter_mask(letter)
    edge = np.minimum(np.minimum(x, 1 - x), np.minimum(y, 1 - y))
    to_letter = distance(letter_area, int(0.2 * N)) / N
    to_field = edge - FIELD

    # Grund: Schnittlinien folgen Buchstabe und Rahmen wie Höhenlinien.
    form = np.minimum(to_letter - HALO, to_field - 0.012)
    wobble = smooth_noise(rng, 14) * 0.0016 + smooth_noise(rng, 50) * 0.0005
    pitch = 0.0125
    wave = np.abs(((form + wobble) / pitch) % 1 - 0.5) * 2
    strength = 0.29 + 0.15 * smooth_noise(rng, 26) + 0.10 * smooth_noise(rng, 90)
    light = (wave < strength) & (form > 0.006)
    # Heller Begleitstrich rund um den Buchstaben, stellenweise unterbrochen.
    light |= (np.abs(to_letter - 0.0165 - wobble * 0.6) < 0.0030 + 0.0008 * smooth_noise(rng, 30)) \
        & (smooth_noise(rng, 22) > -1.1) & (to_field > 0.018)
    block = Block(light)

    room = Room((to_letter < HALO) | (to_field < 0.016))
    ornament(block, room, rng, to_letter=to_letter, to_field=to_field)
    light = np.asarray(block.image, dtype=np.float32) / 255

    # Buchstabe, Feldgrenze und Rahmen.
    light = np.where(to_letter < 0.0085, 0.0, light)
    light = np.where(letter_area, 1.0, light)
    light = np.where(to_field < 0.014, 0.0, light)
    light = np.where(to_field < 0, 1.0, light)
    light = np.where(edge < RULE, 0.0, light)

    if overlay:
        light = overlay(light, letter_area, edge, rng)

    # Hand und Presse: Linien wackeln leicht, Farbe quillt, einzelne Aussetzer.
    dx = smooth_noise(rng, 11) * 0.0011 + smooth_noise(rng, 60) * 0.0004
    dy = smooth_noise(rng, 11) * 0.0011 + smooth_noise(rng, 60) * 0.0004
    keep = np.clip(edge / 0.004, 0, 1)
    sx = np.clip((x + dx * keep) * N, 0, N - 1).astype(int)
    sy = np.clip((y + dy * keep) * N, 0, N - 1).astype(int)
    soft = blur(light[sy, sx], 2.6)
    ink = 1 - soft + smooth_noise(rng, 330) * 0.055
    specks = (smooth_noise(rng, 240) > 3.35) & (soft < 0.3)
    dirt = (smooth_noise(rng, 260) > 3.75) & (soft > 0.7)
    ink = np.where(specks, 0.0, np.where(dirt, 1.0, ink))
    alpha = np.clip((ink - 0.5) * 5 + 0.5, 0, 1) * (0.955 + 0.03 * np.clip(smooth_noise(rng, 120), -1.5, 1.5))
    tone = BAND_TONE * blur(((to_field > 0.004) & (to_letter > 0.004))[sy, sx], 2.0)
    alpha = np.maximum(alpha, tone)
    alpha = Image.fromarray((np.clip(alpha, 0, 1) * 255).astype(np.uint8)).resize((OUT, OUT), Image.LANCZOS)
    out = Image.new("RGBA", (OUT, OUT), INK + (0,))
    out.putalpha(alpha)
    return out


def job(task):
    letter, folder, theme = task
    if theme:
        import themes  # hier, weil themes selbst auf diese Datei zugreift
        image = make(letter, *themes.THEMES[theme])
    else:
        image = make(letter)
    image.save(pathlib.Path(folder) / file_name(letter), optimize=True)
    return letter


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("letters", nargs="?", default=LETTERS)
    parser.add_argument("-o", "--output", default=str(HERE))
    parser.add_argument("-t", "--theme", default="", help="deep (Tentakel) oder flesh (Nähte, Ketten, Gesichter)")
    options = parser.parse_args()
    with Pool(6) as pool:
        for done in pool.imap_unordered(job, [(letter, options.output, options.theme) for letter in options.letters]):
            print(done, end=" ", flush=True)
    print()
