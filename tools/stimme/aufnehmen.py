"""Nimmt alle Stücke aus liste.gd mit Qwen3-TTS auf. Fertige Stücke werden übersprungen, Abbrechen ist also harmlos.
Aufruf: aufnehmen.py <Arbeitsordner> [Stil ...] [--max=N Sekunden]   (Stil: abenteuer_erzaehler, grusel_erzaehlerin, ...)
Arbeitsordner: basis/ (Modell Qwen3-TTS-12Hz-1.7B-Base), vorlagen/*.wav, liste.json; Ergebnis in wav/<Stil>/<Schlüssel>.wav"""
import ctypes, gc, hashlib, json, os, re, sys, time
import numpy as np, soundfile as sf, torch
from qwen_tts import Qwen3TTSModel

HORROR = {"ruf_der_tiefe", "schreiendes_buch"}
SAMPLE = {
    "abenteuer": "Der Regen hat endlich aufgehört. Drei Tage bist du gewandert, einen Brief in der Tasche, dessen Tinte längst verlaufen ist. "
                 "Nur ein Satz ist noch zu lesen: „Kommt nach Grauenfels, ehe der Schatten erwacht.“",
    "grusel": "Der Bus hält nur, weil du darum bittest. Der Fahrer sieht dich nicht an, als er die Tür öffnet. „Morgen fährt keiner“, sagt er. "
              "„Übermorgen auch nicht.“ Dann stehst du allein im Nebel. Es riecht nach Tang und kaltem Rauch."}
SPOKEN = [(" %", " Prozent"), ("3D-", "Drei-D-"), ("FSR 2.2", "FSR zwei Punkt zwei"), ("VSync", "V-Sync"), (" M.", " Emm."), ("\n\n", " "), ("\n", " ")]


def key(text): return hashlib.md5(text.encode()).hexdigest()[:12]


def spoken(text):
    for a, b in SPOKEN: text = text.replace(a, b)
    text = re.sub(r"(\d)×", r"\1 fach", text).replace(" × ", " mal ")
    return text[:-1] + "." if text.endswith(":") else text


def pieces(home):
    out = {}
    for pack, texts in json.load(open(home + "/liste.json")).items():
        mood = "grusel" if pack in HORROR else "abenteuer"
        for text in texts: out.setdefault(mood, {})[key(text)] = text
    return out


def plausible(text, seconds, mood):
    """Deutsch gesprochen sind es etwa 13 Zeichen je Sekunde; weit daneben heißt verschluckt oder hängen geblieben."""
    n = len(text)
    low, high = (n / 24, n / 7 + 1.6) if mood == "abenteuer" else (n / 22, n / 5 + 2.4)
    return low <= seconds <= high


def trim(wav, rate):
    loud = np.flatnonzero(np.abs(wav) > 0.012)
    if not len(loud): return wav[:0]
    return wav[max(loud[0] - int(.04 * rate), 0):loud[-1] + int(.12 * rate)]


def main():
    home = sys.argv[1]
    styles = [a for a in sys.argv[2:] if not a.startswith("--")] or [m + "_" + v for v in ("erzaehler", "erzaehlerin") for m in SAMPLE]
    limit = next((float(a[6:]) for a in sys.argv if a.startswith("--max=")), 1e9)
    gpu = torch.cuda.is_available()
    if not gpu: torch.set_num_threads(int(os.environ.get("KERNE", 12)))
    model = Qwen3TTSModel.from_pretrained(home + "/basis", device_map="cuda:0" if gpu else "cpu", dtype=torch.bfloat16)
    budget = float(os.environ.get("ZEICHEN", 1400))
    start, spoken_seconds, bad = time.time(), 0.0, []
    for style in styles:
        mood = style.split("_")[0]
        out = f"{home}/wav/{style}"; os.makedirs(out, exist_ok=True)
        prompt = model.create_voice_clone_prompt(ref_audio=f"{home}/vorlagen/{style}.wav", ref_text=SAMPLE[mood])
        todo = sorted(((k, t) for k, t in pieces(home)[mood].items() if not os.path.exists(f"{out}/{k}.wav")), key=lambda e: len(e[1]))
        tries, best = {}, {}
        while todo and time.time() - start < limit:
            batch = [todo.pop()]
            while todo and len(batch) < 20 and (len(batch) + 1) * (len(batch[0][1]) + 170) <= budget: batch.append(todo.pop())  # 170: Anteil der Stimmvorlage
            torch.manual_seed(int(time.time()))  # sonst käme ein verworfener Patzer genauso wieder
            longest = max(len(t) for _, t in batch)
            wavs, rate = model.generate_voice_clone(text=[spoken(t) for _, t in batch], language=["German"] * len(batch), voice_clone_prompt=prompt,
                                                    max_new_tokens=int(12.5 * (longest / 5 + 5)))
            again = []
            for (k, t), wav in zip(batch, wavs):
                wav = trim(wav, rate); seconds = len(wav) / rate
                if plausible(t, seconds, mood) or tries.get(k, 0) >= 4:
                    if not plausible(t, seconds, mood): bad.append((style, k, round(seconds, 1), t[:60]))
                    sf.write(f"{out}/{k}.tmp.wav", wav, rate); os.replace(f"{out}/{k}.tmp.wav", f"{out}/{k}.wav"); spoken_seconds += seconds
                else:
                    tries[k] = tries.get(k, 0) + 1; again.append((k, t))
            todo = sorted(todo + again, key=lambda e: len(e[1]))
            del wavs; gc.collect(); ctypes.CDLL("libc.so.6").malloc_trim(0)
            print(f"{style}: noch {len(todo)}, {len(batch)} auf einmal, {spoken_seconds / 60:.1f} min Ton in {(time.time() - start) / 60:.1f} min, wiederholt {len(again)}", flush=True)
    print("fertig" if time.time() - start < limit else "angehalten", "| unsicher:", bad)


if __name__ == "__main__": main()
