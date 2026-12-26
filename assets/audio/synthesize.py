#!/usr/bin/env python3
"""Erzeugt alle Töne des Spiels rein rechnerisch (nur numpy). Aufruf: python3 synthesize.py
Nur die Laute von draußen: python3 synthesize.py draussen"""
import pathlib
import sys
import wave

import numpy as np

RATE = 44100
OUT = pathlib.Path(__file__).resolve().parent
rng = np.random.default_rng(1377)


def t(seconds):
    return np.arange(int(seconds * RATE)) / RATE


def band(signal, low, high):
    """Weiches Bandpassfilter im Frequenzbereich (zirkulär, daher schleifentauglich)."""
    spectrum = np.fft.rfft(signal)
    f = np.maximum(np.fft.rfftfreq(len(signal), 1 / RATE), 1e-3)
    return np.fft.irfft(spectrum / np.sqrt(1 + (low / f) ** 6) / np.sqrt(1 + (f / high) ** 6), len(signal))


def noise(seconds, low, high):
    x = band(rng.standard_normal(int(seconds * RATE)), low, high)
    return x / np.max(np.abs(x))


def bump(x, center, width):
    return np.exp(-(((x - center) / width) ** 2))


def put(target, sound, at, gain=1.0):
    start = int(at * RATE)
    end = min(len(target), start + len(sound))
    target[start:end] += gain * sound[: end - start]


def thud(freq, seconds, low, high):
    x = t(seconds)
    body = np.sin(2 * np.pi * (freq * x + freq * 0.05 * (1 - np.exp(-x * 40)))) * np.exp(-x * 5 / seconds)
    return body + 0.5 * noise(seconds, low, high) * np.exp(-x * 12 / seconds)


def save(name, signal, peak, fade=True):
    signal = signal - np.mean(signal)
    if fade:
        n = int(0.004 * RATE)
        signal[:n] *= np.linspace(0, 1, n)
        n = int(0.03 * RATE)
        signal[-n:] *= np.linspace(1, 0, n)
    data = (signal / np.max(np.abs(signal)) * peak * 32767).astype("<i2")
    with wave.open(str(OUT / f"{name}.wav"), "wb") as f:
        f.setnchannels(1)
        f.setsampwidth(2)
        f.setframerate(RATE)
        f.writeframes(data.tobytes())


def rustle(seconds, density):
    """Papierknistern: viele winzige Knicke."""
    out = np.zeros(int(seconds * RATE))
    for at in rng.uniform(0, seconds - 0.02, int(density * seconds)):
        n = 0.012
        put(out, noise(n, 1800, 9000) * np.exp(-t(n) * 450), at, rng.uniform(0.1, 1) ** 2)
    return out


def page_turn():
    x = t(0.75)
    sweep = noise(0.75, 500, 3500) * bump(x, 0.28, 0.16) + 0.7 * noise(0.75, 2500, 9000) * bump(x, 0.42, 0.12)
    crackle = rustle(0.75, 160) * (bump(x, 0.12, 0.1) + bump(x, 0.5, 0.12))
    out = 0.8 * sweep + 0.6 * crackle
    put(out, thud(110, 0.15, 200, 1500), 0.56, 0.25)
    return out


def book_open():
    x = t(1.3)
    creak = np.zeros_like(x)
    at = 0.05
    while at < 0.6:  # Ledergelenk: kurze, unregelmäßige Ruckler
        put(creak, np.sin(2 * np.pi * rng.uniform(260, 420) * t(0.02)) * np.exp(-t(0.02) * 220), at, rng.uniform(0.3, 1))
        at += rng.uniform(0.012, 0.035)
    out = 0.35 * creak + 0.35 * noise(1.3, 300, 2500) * bump(x, 0.6, 0.25) + 0.3 * rustle(1.3, 90) * bump(x, 0.8, 0.25)
    put(out, thud(75, 0.4, 80, 900), 0.85, 0.9)
    return out


def book_close():
    x = t(1.0)
    out = 0.35 * noise(1.0, 400, 3500) * bump(x, 0.25, 0.15) + 0.2 * rustle(1.0, 100) * bump(x, 0.25, 0.2)
    put(out, thud(62, 0.5, 60, 1400), 0.42, 1.2)
    return out


def knock(freq):
    x = t(0.09)
    tone = sum(a * np.sin(2 * np.pi * freq * m * x + p) for m, a, p in ((1, 1, 0), (2.76, 0.5, 1), (5.4, 0.25, 2)))
    return tone * np.exp(-x * 70) + 0.6 * noise(0.09, 1200, 7000) * np.exp(-x * 160)


def dice_roll():
    out = np.zeros(int(1.9 * RATE))
    at, gap, gain = 0.08, 0.21, 1.0
    while at < 1.6 and gap > 0.02:  # Aufschläge werden dichter und leiser
        put(out, knock(rng.uniform(520, 820)), at, gain)
        put(out, thud(140, 0.12, 100, 700), at, gain * 0.5)
        at += gap * rng.uniform(0.75, 1.2)
        gap *= 0.87
        gain *= 0.86
    return out


def seal():
    x = t(0.9)
    out = np.zeros_like(x)
    for at in (0.02, 0.14, 0.27):
        put(out, thud(95, 0.25, 100, 900), at, 0.8)
    for freq, gain in ((311, 0.35), (466, 0.2), (739, 0.12)):  # dumpfer Metallklang
        out += gain * np.sin(2 * np.pi * freq * x) * np.exp(-x * 7)
    return out


def click():
    x = t(0.07)
    return np.sin(2 * np.pi * 900 * x) * np.exp(-x * 110) + 0.5 * noise(0.07, 1500, 6000) * np.exp(-x * 200)


def fire_loop():
    seconds = 16.0
    n = int(seconds * RATE)
    x = t(seconds)
    flicker = 1 + 0.35 * np.sin(2 * np.pi * 3 * x / seconds + 1) + 0.25 * np.sin(2 * np.pi * 7 * x / seconds)
    out = 0.16 * noise(seconds, 60, 420) * flicker + 0.03 * noise(seconds, 900, 5000)
    pops = np.zeros(n + RATE)
    for at in rng.uniform(0, seconds, 130):
        length = rng.uniform(0.006, 0.03)
        low = rng.uniform(700, 2500)
        put(pops, noise(length, low, low * 3) * np.exp(-t(length) * 5 / length), at, rng.uniform(0.15, 1) ** 3)
    out += 0.8 * pops[:n]
    out[:RATE] += 0.8 * pops[n:]  # Überhang vorne anlegen: nahtlose Schleife
    return out


def wave_shape(x, seconds, cycles, sharpness=1.0, shift=0.0):
    """Weiche Welle 0..1 mit ganzer Anzahl Perioden (schleifentauglich)."""
    return (0.5 - 0.5 * np.cos(2 * np.pi * (cycles * x / seconds + shift))) ** sharpness


def put_round(target, sound, at, gain=1.0):
    """Wie put(), der Überhang beginnt vorne neu: nahtlose Schleife."""
    index = (int(at * RATE) + np.arange(len(sound))) % len(target)
    target[index] += gain * sound


def surf_loop():
    """Ferne Brandung: zwei langsam gegeneinander laufende Wellenzüge."""
    seconds = 24.0
    x = t(seconds)
    near = noise(seconds, 90, 700) * (0.12 + wave_shape(x, seconds, 3, 2.2))
    far = noise(seconds, 60, 320) * (0.25 + 0.7 * wave_shape(x, seconds, 2, 1.5, 0.3))
    foam = noise(seconds, 1200, 4200) * wave_shape(x, seconds, 3, 5.0, -0.06)
    return near + 0.8 * far + 0.1 * foam


def drip_loop():
    """Vereinzelte Tropfen mit leisem Nachhall."""
    out = np.zeros(int(22.0 * RATE))
    x = t(0.35)
    for at in (1.3, 5.9, 7.1, 12.4, 16.8, 20.9):
        freq = rng.uniform(620, 980)
        drop = np.sin(2 * np.pi * (freq * x + freq * 0.9 * x**2)) * np.exp(-x * 26) * np.minimum(x * 400, 1)
        for echo, gain in ((0.0, 1.0), (0.17, 0.3), (0.36, 0.16), (0.61, 0.07)):
            put_round(out, drop, at + echo, gain)
    return out


def breath_loop():
    """Sehr tiefes, langsames Atmen: zwei Züge in 18 Sekunden."""
    seconds = 18.0
    x = t(seconds)
    inhale = wave_shape(x, seconds, 2, 3.0)
    exhale = wave_shape(x, seconds, 2, 2.0, 0.42)
    body = noise(seconds, 45, 170) * (0.6 * inhale + exhale)
    throat = noise(seconds, 170, 420) * (0.35 * inhale + 0.2 * exhale)
    hum = np.sin(2 * np.pi * 52 * x) * exhale  # 52 Hz * 18 s: ganze Perioden
    return body + 0.5 * throat + 0.22 * hum


def heart_loop():
    """Langsamer, gedämpfter Herzschlag."""
    out = np.zeros(int(13.0 * RATE))
    for beat in range(10):
        at = 0.1 + beat * 1.3
        for offset, freq, gain in ((0.0, 58, 1.0), (0.31, 70, 0.6)):
            x = t(0.4)
            thump = np.sin(2 * np.pi * freq * x) + 0.45 * np.sin(2 * np.pi * freq * 2 * x)
            put_round(out, thump * np.minimum(x * 60, 1) * np.exp(-x * 13), at + offset, gain)
    return band(out, 35, 260)


def murmur_loop():
    """Stimmengewirr hinter einer Wand: Sprachmelodie ohne Worte."""
    seconds = 20.0
    n = int(seconds * RATE)
    out = np.zeros(n)
    for pitch in (92, 108, 131, 168, 196):
        melody = band(rng.standard_normal(n), 0.15, 1.2)
        speed = pitch * (1 + 0.1 * melody / np.max(np.abs(melody)))
        phase = np.cumsum(speed) / RATE
        phase *= round(phase[-1]) / phase[-1]
        tone = sum(np.sin(2 * np.pi * m * phase) / m for m in range(1, 7))
        syllables = band(rng.standard_normal(n), 1.5, 4.5)
        pauses = band(rng.standard_normal(n), 0.05, 0.35)
        out += tone * np.clip(syllables / np.std(syllables), 0, 2) * np.clip(0.6 + pauses / np.std(pauses), 0, 1.5)
    return band(out, 130, 480)


def ink():
    """Tinte zieht ins Papier: ein weiches, feuchtes Streichen."""
    x = t(1.5)
    out = noise(1.5, 250, 1100) * bump(x, 0.55, 0.28) + 0.35 * noise(1.5, 1400, 3800) * bump(x, 0.9, 0.25)
    return out * wave_shape(x, 1.5, 1, 0.5)


def whisper():
    """Flüstern ohne Worte."""
    x = t(1.7)
    out = np.zeros_like(x)
    for at, low in ((0.3, 1700), (0.52, 2600), (0.78, 1500), (1.0, 3000), (1.28, 2000)):
        out += noise(1.7, low, low * 2) * bump(x, at, 0.075) * rng.uniform(0.5, 1)
    return out + 0.25 * noise(1.7, 700, 1600) * bump(x, 0.8, 0.4)


def rain_loop():
    """Gleichmäßiger Regen auf Stein, dazwischen einzelne schwere Tropfen."""
    seconds = 14.0
    x = t(seconds)
    out = noise(seconds, 900, 7000) * (0.8 + 0.2 * wave_shape(x, seconds, 3)) + 0.5 * noise(seconds, 180, 900)
    for at in rng.uniform(0, seconds, 260):
        put_round(out, noise(0.02, 1500, 5000) * np.exp(-t(0.02) * 260), at, rng.uniform(0.2, 0.9))
    return out


def tail(sound, seconds, gain=0.35):
    """Dichter Nachhall wie in einer Steinhalle."""
    n = int(seconds * RATE)
    room = rng.standard_normal(n) * np.exp(-t(seconds)[:n] * 5 / seconds)
    size = len(sound) + n
    wet = np.fft.irfft(np.fft.rfft(sound, size) * np.fft.rfft(band(room, 120, 3800), size), size)
    out = np.zeros(size)
    out[: len(sound)] = sound / np.max(np.abs(sound))
    return out + gain * wet / np.max(np.abs(wet))


def comic_boom():
    x = t(1.3)
    sweep = np.sin(2 * np.pi * (34 * x + 14 * (1 - np.exp(-x * 9)))) * np.exp(-x * 3.2)
    return tail(np.tanh(2.2 * sweep) + 0.7 * noise(1.3, 60, 1600) * np.exp(-x * 7), 1.2)


def comic_crash():
    """Kirchenfenster: Schlag, dann Glasregen."""
    out = np.zeros(int(1.9 * RATE))
    put(out, thud(70, 0.5, 80, 2500), 0.0, 1.0)
    put(out, noise(0.5, 2200, 11000) * np.exp(-t(0.5) * 9), 0.01, 0.9)
    for at in 0.04 + rng.exponential(0.42, 90):
        if at < 1.7:
            length = rng.uniform(0.05, 0.22)
            y = t(length)
            freq = rng.uniform(1900, 7200)
            ping = sum(np.sin(2 * np.pi * freq * m * y) / m for m in (1, 1.53, 2.31)) * np.exp(-y * 6 / length)
            put(out, ping, at, rng.uniform(0.05, 0.28))
    return tail(out, 0.9, 0.22)


def comic_clang():
    """Schwert auf Kette."""
    x = t(1.5)
    out = noise(1.5, 1500, 9000) * np.exp(-x * 45)
    for freq, gain, decay in ((523, 0.5, 4), (871, 0.7, 5), (1397, 0.8, 6), (2143, 0.6, 8), (3391, 0.5, 11), (4817, 0.3, 15)):
        out += gain * np.sin(2 * np.pi * freq * x + 0.4 * np.sin(2 * np.pi * 6 * x)) * np.exp(-x * decay)
    for at in (0.16, 0.25, 0.31, 0.42, 0.55):
        put(out, knock(rng.uniform(1500, 2600)), at, 0.35)
    return tail(out, 0.9, 0.25)


def comic_screech():
    """Kreischen aus vielen Kehlen."""
    seconds = 1.5
    x = t(seconds)
    out = np.zeros_like(x)
    for base in (610, 745, 880, 1090):
        bend = base * (1 + 0.35 * bump(x, 0.35, 0.3) - 0.25 * x / seconds) * (1 + 0.03 * np.sin(2 * np.pi * rng.uniform(17, 29) * x))
        phase = 2 * np.pi * np.cumsum(bend) / RATE
        out += np.tanh(3 * np.sin(phase)) * bump(x, 0.5, 0.34)
    return tail(band(out, 500, 4200) + 0.5 * noise(seconds, 1400, 6000) * bump(x, 0.5, 0.36), 1.1, 0.4)


def comic_splash():
    x = t(1.7)
    out = noise(1.7, 250, 3200) * (np.exp(-x * 4.5) * np.minimum(x * 60, 1)) + 0.5 * noise(1.7, 1800, 7500) * bump(x, 0.42, 0.24)
    put(out, thud(58, 0.6, 50, 500), 0.0, 1.0)
    for at in rng.uniform(0.5, 1.4, 22):
        y = t(0.07)
        put(out, np.sin(2 * np.pi * (rng.uniform(500, 1100) * y + 2600 * y**2)) * np.exp(-y * 60), at, rng.uniform(0.05, 0.18))
    return tail(out, 0.8, 0.2)


def comic_thunder():
    """Ferner Donner, rollt mehrmals an."""
    seconds = 4.2
    x = t(seconds)
    roll = sum(g * bump(x, c, w) for c, w, g in ((0.7, 0.28, 0.8), (1.3, 0.35, 1.0), (2.1, 0.5, 0.6), (3.0, 0.5, 0.25)))
    return noise(seconds, 28, 190) * roll + 0.15 * noise(seconds, 190, 700) * bump(x, 0.8, 0.4)


def wind_loop():
    """Böen, dazu ein leises Pfeifen auf ihren Spitzen."""
    seconds = 24.0
    x = t(seconds)
    gust = 0.25 + 0.5 * wave_shape(x, seconds, 3, 1.6) + 0.4 * wave_shape(x, seconds, 5, 2.4, 0.2)
    out = noise(seconds, 90, 620) * gust
    for low, high, shift in ((410, 470, 0.0), (560, 640, 0.35)):
        out += 0.16 * noise(seconds, low, high) * wave_shape(x, seconds, 2, 4.0, shift)
    return out + 0.05 * noise(seconds, 1500, 5000) * gust**2


def night_loop():
    """Grillen in der Ferne und zweimal eine Eule."""
    seconds = 22.0
    n = int(seconds * RATE)
    out = 0.05 * noise(seconds, 200, 900)
    for freq, every, gain in ((4150, 0.62, 0.30), (4620, 0.81, 0.18), (3890, 1.13, 0.12)):
        count = round(seconds / every)
        for index in range(count):
            if rng.random() < 0.2:
                continue
            x = t(0.24)
            pulses = np.clip(np.sin(2 * np.pi * 29 * x), 0, 1) ** 2
            put_round(out, np.sin(2 * np.pi * freq * x) * pulses * bump(x, 0.12, 0.07), index * seconds / count + rng.uniform(0, 0.06), gain)
    for at in (6.2, 15.7):
        for offset, length, gain in ((0.0, 0.45, 0.5), (0.75, 0.16, 0.3), (0.98, 0.16, 0.3), (1.22, 0.7, 0.55)):
            x = t(length)
            hoot = np.sin(2 * np.pi * (372 * x + 9 * np.sin(np.pi * x / length))) + 0.12 * np.sin(4 * np.pi * 372 * x)
            for echo, level in ((0.0, 1.0), (0.23, 0.25), (0.47, 0.1)):
                put_round(out, hoot * np.sin(np.pi * x / length) ** 1.2, at + offset + echo, gain * level)
    return out[:n]


def stream_loop():
    """Rauschendes Wasser mit Glucksen."""
    seconds = 16.0
    x = t(seconds)
    out = 0.7 * noise(seconds, 180, 1500) * (0.85 + 0.15 * wave_shape(x, seconds, 5)) + 0.25 * noise(seconds, 1500, 6000)
    for at in rng.uniform(0, seconds, 190):
        length = rng.uniform(0.03, 0.09)
        y = t(length)
        freq = rng.uniform(300, 900)
        put_round(out, np.sin(2 * np.pi * (freq * y + freq * 3 * y**2)) * np.sin(np.pi * y / length) ** 2, at, rng.uniform(0.05, 0.3))
    return out


def chime_loop():
    """Sternenglanz: weicher Grundton und vereinzelte gläserne Töne."""
    seconds = 24.0
    x = t(seconds)
    out = np.zeros_like(x)
    for freq, cycles, gain in ((110, 2, 0.20), (165, 3, 0.15), (220, 1, 0.10), (330, 4, 0.05)):  # ganze Perioden in 24 s
        out += gain * np.sin(2 * np.pi * freq * x) * (0.4 + 0.6 * wave_shape(x, seconds, cycles, 1.0, freq / 500))
    for at in np.sort(rng.uniform(0, seconds, 17)):
        freq = 440 * 2 ** (rng.choice((0, 3, 5, 7, 10, 12, 15, 19)) / 12) * 2
        y = t(3.2)
        bell = sum(g * np.sin(2 * np.pi * freq * m * y) * np.exp(-y * d) for m, g, d in ((1, 1, 1.5), (2.01, 0.35, 2.6), (3.9, 0.12, 5)))
        put_round(out, bell * np.minimum(y * 90, 1), at, rng.uniform(0.05, 0.2))
    return out


def chant_loop():
    """Mönchsgesang hinter dicken Mauern: ein Halteton, darüber eine langsame Melodie ohne Worte."""
    seconds = 32.0
    out = np.zeros(int(seconds * RATE))

    def voice(freq, length, detune):
        y = t(length)
        speed = freq * (1 + detune + 0.004 * np.sin(2 * np.pi * rng.uniform(4.2, 5.2) * y + rng.uniform(0, 6)))
        phase = 2 * np.pi * np.cumsum(speed) / RATE
        tone = np.zeros_like(y)
        for m in range(1, 16):  # Vokal „o“
            f = freq * m
            tone += (np.exp(-(((f - 420) / 170) ** 2)) + 0.45 * np.exp(-(((f - 800) / 190) ** 2)) + 0.12 / m) * np.sin(m * phase)
        return tone * np.minimum(y / 0.35, 1) * np.minimum((length - y) / 0.5, 1)

    melody = ((0, 3.4, 0), (3.2, 1.8, 2), (4.8, 1.8, 3), (6.4, 3.6, 2), (9.8, 2.0, 0), (11.6, 3.6, -2),
        (16.0, 2.2, 3), (18.0, 1.8, 5), (19.6, 3.2, 7), (22.6, 1.8, 5), (24.2, 1.8, 3), (25.8, 4.4, 0))
    for at, length, step in melody:
        for detune in (-0.004, 0.0, 0.005):
            put_round(out, voice(146.8 * 2 ** (step / 12), length, detune), at + rng.uniform(0, 0.07), 0.5)
    for at in (0.0, 15.8):
        for detune in (-0.003, 0.004):
            put_round(out, voice(73.4, 15.0, detune), at, 0.4)
    room = rng.standard_normal(int(2.6 * RATE)) * np.exp(-t(2.6) * 2.2)
    wet = np.fft.irfft(np.fft.rfft(out) * np.fft.rfft(band(room, 90, 1400), len(out)), len(out))
    return band(0.35 * out / np.max(np.abs(out)) + wet / np.max(np.abs(wet)), 60, 1500)


def owl():
    """Waldkauz mit Widerhall am Waldrand."""
    out = np.zeros(int(4.0 * RATE))
    for offset, length, gain in ((0.0, 0.6, 0.7), (1.15, 0.14, 0.4), (1.38, 0.95, 1.0)):
        x = t(length)
        trill = 1 + 0.45 * np.sin(2 * np.pi * 13 * x) * (length > 0.8)
        put(out, np.sin(2 * np.pi * (365 * x + 12 * np.sin(np.pi * x / length))) * np.sin(np.pi * x / length) ** 0.8 * trill, offset, gain)
    return tail(out, 1.8, 0.45)


def wolf():
    """Ein Wolf heult, ein zweiter antwortet weiter weg."""
    out = np.zeros(int(7.0 * RATE))
    for at, base, length, gain in ((0.0, 290, 3.6, 1.0), (2.7, 345, 3.4, 0.45)):
        x = t(length)
        s = x / length
        pitch = base * (1 + 0.62 * np.clip(s / 0.18, 0, 1) ** 0.7 - 0.35 * np.clip((s - 0.62) / 0.38, 0, 1) ** 1.5 + 0.008 * np.sin(2 * np.pi * 5.2 * x))
        phase = 2 * np.pi * np.cumsum(pitch) / RATE
        voice = np.sin(phase) + 0.35 * np.sin(2 * phase) + 0.12 * np.sin(3 * phase) + 0.05 * noise(length, 300, 1400)
        put(out, voice * np.clip(s / 0.12, 0, 1) * np.clip((1 - s) / 0.35, 0, 1), at, gain)
    return tail(out, 2.4, 0.6)


def bell():
    """Kirchenglocke im Dorf, drei Schläge."""
    out = np.zeros(int(11.0 * RATE))
    x = t(5.0)
    stroke = sum(g * np.sin(2 * np.pi * 196 * k * x) * np.exp(-x * d) for k, g, d in
        ((0.5, 0.6, 0.55), (1.0, 1.0, 0.8), (1.19, 0.7, 1.0), (1.5, 0.35, 1.4), (2.0, 0.6, 1.6), (2.52, 0.25, 2.6), (3.01, 0.2, 3.5), (4.1, 0.1, 5.0)))
    for index in range(3):
        put(out, stroke, index * 2.7, 1.0 - 0.06 * index)
    return tail(out, 1.6, 0.3)


def hoofs():
    """Ein Reiter trabt übers Pflaster vorbei."""
    seconds = 8.0
    out = np.zeros(int(seconds * RATE))
    at = 0.1
    while at < seconds - 0.4:
        near = np.exp(-(((at - 4.0) / 1.9) ** 2))
        for offset, freq in ((0.0, 420), (0.085, 510)):
            x = t(0.09)
            clop = np.sin(2 * np.pi * freq * rng.uniform(0.95, 1.05) * x) * np.exp(-x * 70) + 0.5 * noise(0.09, 500, 2600) * np.exp(-x * 110)
            put(out, clop, at + offset + rng.uniform(0, 0.012), near * rng.uniform(0.7, 1.0))
        at += 0.36
    return tail(out, 0.7, 0.25)


def gust():
    """Eine Böe fährt ums Haus und rüttelt am Laden."""
    seconds = 5.0
    x = t(seconds)
    swell = bump(x, 1.9, 0.9) + 0.5 * bump(x, 3.2, 0.7)
    out = noise(seconds, 90, 700) * swell + 0.35 * noise(seconds, 480, 620) * swell**2
    for at in (1.7, 1.86, 2.1, 2.55, 2.68):
        put(out, thud(150, 0.12, 200, 1800), at, rng.uniform(0.15, 0.4))
    return out


def thunder_far():
    """Donner hinter den Hügeln, rollt lange aus."""
    seconds = 7.0
    x = t(seconds)
    roll = sum(g * bump(x, c, w) for c, w, g in ((0.9, 0.4, 0.7), (1.8, 0.45, 1.0), (3.0, 0.6, 0.65), (4.4, 0.8, 0.35)))
    return noise(seconds, 26, 170) * roll * (0.75 + 0.25 * noise(seconds, 1, 7)) + 0.12 * noise(seconds, 170, 600) * roll


def thunder_near():
    """Naher Einschlag: Krachen, dann tiefes Rollen."""
    seconds = 6.5
    x = t(seconds)
    crack = noise(seconds, 300, 4200) * (np.exp(-x * 9) + 0.6 * np.exp(-np.maximum(x - 0.16, 0) * 7) * (x > 0.16))
    roll = np.clip(x / 0.12, 0, 1) * np.exp(-x * 0.8) + 0.5 * bump(x, 2.4, 0.5)
    return 0.55 * crack + noise(seconds, 24, 260) * roll * (0.75 + 0.25 * noise(seconds, 1, 9))


if __name__ == "__main__":
    only_outside = "draussen" in sys.argv
    # Eigener Zufall: Die Laute von draußen hängen nicht von allem davor ab.
    before, rng = rng, np.random.default_rng(2026)
    for maker, peak in ((owl, 0.30), (wolf, 0.30), (bell, 0.26), (hoofs, 0.34), (gust, 0.45), (thunder_far, 0.55), (thunder_near, 0.75)):
        save(maker.__name__, maker(), peak)
    rng = before
    if only_outside:
        sys.exit()
    for maker, peak in ((page_turn, 0.6), (book_open, 0.7), (book_close, 0.8), (dice_roll, 0.75), (seal, 0.65), (click, 0.35)):
        save(maker.__name__, maker(), peak)
    save("fire_loop", fire_loop(), 0.5, fade=False)
    # Neue Töne immer hinten anfügen: So bleiben die Dateien davor bitgenau gleich.
    for maker, peak in ((surf_loop, 0.5), (drip_loop, 0.5), (breath_loop, 0.6), (heart_loop, 0.6), (murmur_loop, 0.5)):
        save(maker.__name__, maker(), peak, fade=False)
    for maker, peak in ((ink, 0.22), (whisper, 0.16)):
        save(maker.__name__, maker(), peak)
    save("rain_loop", rain_loop(), 0.5, fade=False)
    for maker, peak in ((comic_boom, 0.6), (comic_crash, 0.55), (comic_clang, 0.4), (comic_screech, 0.32), (comic_splash, 0.5), (comic_thunder, 0.4)):
        save(maker.__name__, maker(), peak)
    for maker, peak in ((wind_loop, 0.5), (night_loop, 0.4), (stream_loop, 0.5), (chime_loop, 0.4), (chant_loop, 0.5)):
        save(maker.__name__, maker(), peak, fade=False)
