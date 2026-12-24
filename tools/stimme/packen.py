"""Packt die Aufnahmen zu Stimmdateien fürs Spiel (Aufbau: scripts/ui/speaker.gd). Bücher mit fehlenden Stücken werden gemeldet und ausgelassen.
Aufruf: packen.py <Arbeitsordner>"""
import json, os, struct, subprocess, sys
from concurrent.futures import ThreadPoolExecutor
from aufnehmen import HORROR, key

home, root = sys.argv[1], os.path.abspath(os.path.join(os.path.dirname(__file__), "../.."))


def ogg(style, k):
    source, target = f"{home}/wav/{style}/{k}.wav", f"{home}/ogg/{style}/{k}.ogg"
    if not os.path.exists(source): return False
    if not os.path.exists(target) or os.path.getmtime(target) < os.path.getmtime(source):
        os.makedirs(os.path.dirname(target), exist_ok=True)
        level = 0.079 if style.startswith("abenteuer") else 0.062
        seconds = (os.path.getsize(source) - 44) / 48000
        # Lange Stücke auf gleiche Lautheit; bei kurzen misst loudnorm Unsinn, da reicht ein Begrenzer.
        loud = "loudnorm=I=-19:TP=-1.5:LRA=11" if seconds > 4 else "alimiter=limit=0.8"
        subprocess.run(["ffmpeg", "-loglevel", "error", "-y", "-i", source, "-af", loud, "-ar", "24000", "-ac", "1", "-c:a", "libvorbis", "-q:a", "2", target], check=True)
    return True


for voice in ("erzaehler", "erzaehlerin"):
    for pack, texts in json.load(open(home + "/liste.json")).items():
        style = ("grusel_" if pack in HORROR else "abenteuer_") + voice
        keys = [key(t) for t in texts]
        with ThreadPoolExecutor(6) as pool: there = list(pool.map(lambda k: ogg(style, k), keys))
        if not all(there):
            print(f"{voice}/{pack}: {there.count(False)} von {len(keys)} fehlen noch"); continue
        index, data = {}, b""
        for k in keys:
            clip = open(f"{home}/ogg/{style}/{k}.ogg", "rb").read(); index[k] = [len(data), len(clip)]; data += clip
        head = json.dumps(index).encode()
        path = f"{root}/comics/{pack}/stimme/{voice}.stimme" if os.path.isdir(f"{root}/comics/{pack}") else f"{root}/assets/stimme/{voice}/{pack}.stimme"
        os.makedirs(os.path.dirname(path), exist_ok=True)
        open(path, "wb").write(struct.pack("<I", len(head)) + head + data)
        print(f"{voice}/{pack}: {len(keys)} Stücke, {len(data) / 1e6:.1f} MB")
