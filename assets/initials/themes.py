"""Buchgebundene Verzierungen für generate.py:  python3 generate.py -t deep -o deep

deep:  Tentakel mit Saugnäpfen wachsen hinter Rahmen und Buchstabe hervor, dazwischen Luftblasen.
flesh: Schreiende Gesichter und Ketten im Grund, der Buchstabe ist mit groben Stichen angenäht.
"""
import math

import numpy as np

import generate as g

C = 6                 # Vergröberung für die Platzsuche
M = g.N // C


class Space:
    """Freier Platz; jede gesetzte Form wird eingetragen und macht ihn kleiner."""

    def __init__(self, to_letter, to_field):
        self.letter = to_letter[C // 2::C, C // 2::C] < 1e-4
        self.frame = to_field[C // 2::C, C // 2::C] < 0.014
        self.used = np.zeros((M, M), bool)
        self.y, self.x = (np.mgrid[0:M, 0:M].astype(np.float32) + 0.5) / M
        self.update()

    def update(self):
        far = int(0.22 * M)
        self.d_letter = g.distance(self.letter | self.used, far) / M
        self.d_frame = g.distance(self.frame | self.used, far) / M
        self.d = np.minimum(self.d_letter, self.d_frame)

    def add_disc(self, x, y, rx, ry):
        self.used |= ((self.x - x) / rx) ** 2 + ((self.y - y) / ry) ** 2 < 1
        self.update()

    def add_line(self, line, half):
        for (px, py), h in zip(line, np.broadcast_to(half, len(line))):
            r = h + 1.0 / M
            x0, x1 = max(int((px - r) * M), 0), int((px + r) * M) + 2
            y0, y1 = max(int((py - r) * M), 0), int((py + r) * M) + 2
            box = (slice(y0, y1), slice(x0, x1))
            self.used[box] |= (self.x[box] - px) ** 2 + (self.y[box] - py) ** 2 < r * r
        self.update()

    def look(self, field, p):
        i = np.clip((p * M).astype(int), 0, M - 1)
        return field[i[..., 1], i[..., 0]]


def grow(space, rng, count, width, length, turns, taper, gap):
    """Bester von vielen Zufallsarmen: beginnt verdeckt an einem Rand und läuft frei in den Grund."""
    steps = 90
    u = np.linspace(0, 1, steps)
    # Startpunkte dicht am Rahmen oder am Buchstaben, Richtung weg davon.
    near_frame = (space.d_frame < 0.012) & (space.d_letter > 0.03) & ~space.frame & ~space.used
    near_letter = (space.d_letter < 0.012) & (space.d_frame > 0.03) & ~space.letter & ~space.used
    picks = []
    for mask, field, kind in ((near_frame, space.d_frame, 0), (near_letter, space.d_letter, 1)):
        ys, xs = np.nonzero(mask)
        if len(ys):
            k = rng.integers(0, len(ys), count)
            gy, gx = np.gradient(field)
            heading = np.arctan2(gy[ys[k], xs[k]], gx[ys[k], xs[k]])
            picks.append((np.stack([(xs[k] + 0.5) / M, (ys[k] + 0.5) / M], 1), heading, np.full(count, kind)))
    if not picks:
        return None
    start, heading, kind = (np.concatenate(v) for v in zip(*picks))
    n = len(start)
    size = rng.uniform(*length, n)[:, None]
    half = rng.uniform(*width, n)[:, None] * (taper(u)[None] if taper else np.ones((1, steps)))
    side = rng.choice([-1.0, 1.0], n)[:, None]
    bend = rng.uniform(-0.5, 1.5, n)[:, None]
    curl = rng.uniform(*turns, n)[:, None] * 2 * math.pi
    theta = heading[:, None] + rng.uniform(-0.6, 0.6, n)[:, None] \
        + side * (-bend * np.sin(math.pi * np.minimum(u * 1.5, 1)) + curl * u ** 2.6)
    step = size / (steps - 1)
    path = np.stack([np.cumsum(np.cos(theta) * step, 1), np.cumsum(np.sin(theta) * step, 1)], 2)
    path += (start - 0.012 * np.stack([np.cos(heading), np.sin(heading)], 1))[:, None] - path[:, :1]
    d_frame, d_letter = space.look(space.d_frame, path), space.look(space.d_letter, path)
    rooted = u[None] * size < half[:, :1] * 1.5 + 0.02       # der Ansatz darf hinter seinem Rand verschwinden
    need = half + gap
    good = (np.where(rooted & (kind == 0)[:, None], 1, d_frame) > need) \
        & (np.where(rooted & (kind == 1)[:, None], 1, d_letter) > need)
    good &= ~space.look(space.used, path)
    fits = good.all(1)
    score = (half * step).sum(1) * rng.uniform(0.75, 1.25, n)
    for k in np.argsort(-np.where(fits, score, -1))[:60]:
        if not fits[k]:
            return None
        line, h = path[k], half[k]
        apart = np.sqrt(((line[:, None] - line[None]) ** 2).sum(2)) - h[:, None] - h[None] - g.CONTOUR * 1.1
        along = np.abs(u[:, None] - u[None]) * size[k, 0]
        if (apart[along > (h[:, None] + h[None]) * 1.6 + g.CONTOUR] > 0).all():
            return line, h, side[k, 0]
    return None


def disc(block, x, y, rx, ry, value, angle=0.0):
    t = np.linspace(0, 2 * math.pi, 40)
    c, s = math.cos(angle), math.sin(angle)
    px, py = rx * np.cos(t), ry * np.sin(t)
    block.draw.polygon([((x + a * c - b * s) * g.N, (y + a * s + b * c) * g.N) for a, b in zip(px, py)], fill=value)


# --- deep: Tentakel -----------------------------------------------------------------------------

def tentacle(block, line, half, side, rng):
    fine = np.linspace(0, 1, 400)
    u = np.linspace(0, 1, len(line))
    line = np.stack([np.interp(fine, u, line[:, 0]), np.interp(fine, u, line[:, 1])], 1)
    half = np.interp(fine, u, half)
    n = g.normals(line) * side                     # zeigt zur Innenseite der Spirale
    block.ribbon(line, half + g.CONTOUR, 0)
    disc(block, *line[-1], half[-1] + g.CONTOUR, half[-1] + g.CONTOUR, 0)
    block.ribbon(line, half, 255)
    disc(block, *line[-1], half[-1], half[-1], 255)
    # Rücken: kurze Kerben quer und eine Schattenlinie längs.
    at = 0.0
    length = np.concatenate([[0], np.cumsum(np.hypot(*np.diff(line, axis=0).T))])
    while at < length[-1] * 0.9:
        k = int(np.searchsorted(length, at))
        k = min(k, len(line) - 1)
        a, b = line[k] - n[k] * half[k] * 1.0, line[k] - n[k] * half[k] * rng.uniform(0.3, 0.6)
        block.cut(np.linspace(a, b, 6), 0.0021, 0)
        at += max(half[k] * 0.42, 0.007)
    block.cut((line - n * half[:, None] * 0.18)[20:330], 0.0017, 0)
    # Saugnäpfe an der Innenseite, zur Spitze hin kleiner.
    at = half[0] * 1.2
    while at < length[-1] * 0.93:
        k = min(int(np.searchsorted(length, at)), len(line) - 1)
        r = half[k] * 0.44
        if r > 0.0035:
            x, y = line[k] + n[k] * half[k] * 0.48
            tangent = math.atan2(*(n[k][::-1])) + math.pi / 2
            disc(block, x, y, r, r * 0.86, 0, tangent)
            disc(block, x, y, r * 0.66, r * 0.55, 255, tangent)
            if r > 0.007:
                disc(block, x, y, r * 0.27, r * 0.24, 0, tangent)
        at += max(r * 2.25, 0.008)


def deep(block, room, rng, to_letter, to_field):
    space = Space(to_letter, to_field)
    taper = lambda u: 0.09 + 0.91 * (1 - u) ** 0.85
    arms = []
    for width, length, tries in (((0.030, 0.046), (0.45, 1.0), 5), ((0.021, 0.034), (0.28, 0.7), 9), ((0.013, 0.022), (0.14, 0.4), 12)):
        for _ in range(tries):
            arm = grow(space, rng, 5000, width, length, (0.8, 1.75), taper, g.CONTOUR + 0.003)
            if arm is None:
                break
            arms.append(arm)
            space.add_line(arm[0], arm[1] + g.CONTOUR)
    for arm in arms:
        tentacle(block, *arm, rng)
    # Luftblasen in den Lücken
    for _ in range(26):
        ys, xs = np.nonzero(space.d > 0.017)
        if not len(ys):
            break
        k = rng.integers(len(ys))
        x, y = (xs[k] + 0.5) / M, (ys[k] + 0.5) / M
        r = min(space.d[ys[k], xs[k]] - 0.008, rng.uniform(0.008, 0.019))
        disc(block, x, y, r + 0.006, r + 0.006, 0)
        disc(block, x, y, r, r, 255)
        disc(block, x, y, r * 0.62, r * 0.62, 0)
        disc(block, x - r * 0.25, y - r * 0.25, r * 0.2, r * 0.2, 255)
        space.add_disc(x, y, r + 0.008, r + 0.008)


# --- flesh: Gesichter, Ketten, Stiche -----------------------------------------------------------

def face(block, x, y, r, rng):
    """Schreiendes Gesicht, Höhe 2r."""
    tilt = rng.uniform(-0.28, 0.28)
    c, s = math.cos(tilt), math.sin(tilt)
    to = lambda a, b: np.array([x + r * (a * c - b * s), y + r * (a * s + b * c)])

    def shape(points, value):
        block.draw.polygon([tuple(to(*p) * g.N) for p in points], fill=value)

    def oval(a, b, ra, rb, value, lean=0.0):
        disc(block, *to(a, b), ra * r, rb * r, value, tilt + lean)

    def stroke(points, width):
        points = np.array(points, float)
        t = np.linspace(0, 1, len(points))
        f = np.linspace(0, 1, 26)
        poly = [np.polyval(np.polyfit(t, points[:, i], len(points) - 1), f) for i in (0, 1)]
        block.cut(np.array([to(a, b) for a, b in zip(*poly)]), width * r, 0)

    t = np.linspace(0, 2 * math.pi, 70)
    wide = 0.70 - 0.13 * np.sin(t) + 0.025 * np.sin(3 * t + rng.uniform(0, 6))
    outline = np.stack([wide * np.cos(t), 0.97 * np.sin(t)], 1)
    grow_by = 1 + g.CONTOUR / r * 1.1
    shape(outline * grow_by, 0)
    shape(outline, 255)
    drop = rng.uniform(-0.04, 0.04)
    for m in (-1, 1):
        oval(m * 0.29, -0.20 + m * drop, 0.195, 0.165, 0, m * 0.45)              # leere Augenhöhlen
        stroke([(m * 0.12, -0.02), (m * 0.30, 0.06), (m * 0.50, -0.04)], 0.026)   # Tränensäcke
        stroke([(m * 0.09, -0.36), (m * 0.30, -0.50), (m * 0.54, -0.30)], 0.040)   # Brauen
        stroke([(m * 0.14, 0.06), (m * 0.40, 0.20), (m * 0.42, 0.62)], 0.036)     # Wangenfalten
        stroke([(m * 0.52, 0.00), (m * 0.56, 0.22), (m * 0.48, 0.50)], 0.026)
        oval(m * 0.06, 0.06, 0.035, 0.026, 0)
    stroke([(-0.30, -0.66), (0.0, -0.60), (0.30, -0.66)], 0.028)
    stroke([(-0.22, -0.80), (0.0, -0.75), (0.22, -0.80)], 0.024)
    stroke([(-0.045, -0.30), (-0.07, -0.12), (-0.05, 0.02)], 0.022)
    oval(0, 0.46, 0.235, 0.335, 0)                                               # Mund
    for k in (-1, 0, 1):                                                         # Zähne
        oval(k * 0.09, 0.205 + 0.018 * abs(k), 0.036, 0.055, 255)
    oval(0, 0.70, 0.12, 0.055, 255)


def chain(block, line, half, rng):
    """Kettenglieder abwechselnd flach und hochkant."""
    line, length = g.resample(line, 0.002)
    h = float(half[0])
    pitch = h * 2.05
    count = max(2, int(length / pitch))
    spots = np.linspace(0, len(line) - 1, count + 1)
    middle = ((spots[:-1] + spots[1:]) / 2).astype(int)
    way = np.gradient(line, axis=0)
    for turn_, order in ((0, 0), (1, 1)):
        for k, i in enumerate(middle):
            if k % 2 != turn_:
                continue
            angle = math.atan2(way[i][1], way[i][0])
            x, y = line[i]
            if turn_ == 0:
                disc(block, x, y, h * 1.65 + g.CONTOUR, h + g.CONTOUR, 0, angle)
                disc(block, x, y, h * 1.65, h, 255, angle)
                disc(block, x, y, h * 1.05, h * 0.46, 0, angle)
            else:
                disc(block, x, y, h * 1.45 + g.CONTOUR * 0.8, h * 0.40 + g.CONTOUR * 0.8, 0, angle)
                disc(block, x, y, h * 1.45, h * 0.40, 255, angle)


def flesh(block, room, rng, to_letter, to_field):
    space = Space(to_letter, to_field)
    for number in range(3):
        best = np.unravel_index(np.argmax(space.d + rng.uniform(0, 0.006, space.d.shape)), space.d.shape)
        room_here = space.d[best]
        if room_here < 0.052:
            break
        x, y = (best[1] + 0.5) / M, (best[0] + 0.5) / M
        r = min(room_here * 1.18 - g.CONTOUR, 0.17)
        face(block, x, y, r, rng)
        space.add_disc(x, y, r * 0.80 + g.CONTOUR, r + g.CONTOUR)
    for width, length, tries in (((0.024, 0.029), (0.24, 0.9), 6), ((0.019, 0.022), (0.16, 0.6), 7)):
        for _ in range(tries):
            arm = grow(space, rng, 5000, width, length, (0.0, 0.45), None, g.CONTOUR + 0.002)
            if arm is None:
                break
            chain(block, arm[0], arm[1], rng)
            space.add_line(arm[0], arm[1] + g.CONTOUR)


def stitches(light, letter_area, edge, rng):
    """Grobe Stiche über die Kante des Buchstabens: auf hellem Grund dunkel, auf dunklem hell."""
    soft = g.blur(letter_area, 14)
    gy, gx = np.gradient(soft)
    size = np.hypot(gx, gy)
    ys, xs = np.nonzero((np.abs(soft - 0.5) < 0.06) & (size > 0.55 * size.max()))
    kept = np.zeros((0, 2))
    mask = g.Image.new("L", (g.N, g.N), 0)
    draw = g.ImageDraw.Draw(mask)
    for k in rng.permutation(len(ys))[:9000]:
        p = np.array([xs[k], ys[k]], float)
        if len(kept) and np.hypot(*(kept - p).T).min() < 0.047 * g.N:
            continue
        kept = np.vstack([kept, p])
        way = np.array([gx[ys[k], xs[k]], gy[ys[k], xs[k]]]) / size[ys[k], xs[k]]
        lean = rng.uniform(-0.35, 0.35)
        way = np.array([way[0] * math.cos(lean) - way[1] * math.sin(lean), way[0] * math.sin(lean) + way[1] * math.cos(lean)])
        a, b = p - way * 0.016 * g.N, p + way * 0.021 * g.N
        draw.line([tuple(a), tuple(b)], fill=255, width=int(0.0068 * g.N))
        for q in (a, b):
            r = 0.0052 * g.N
            draw.ellipse([q[0] - r, q[1] - r, q[0] + r, q[1] + r], fill=255)
    thread = np.asarray(mask) > 127
    return np.where(thread, np.where(letter_area, 0.0, 1.0), light)


THEMES = {"deep": (deep, None), "flesh": (flesh, stitches)}
