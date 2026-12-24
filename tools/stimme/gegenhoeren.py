"""Schreibt mit Whisper mit, was in den Aufnahmen zu hören ist, und vergleicht es mit dem Buchtext.
Aufruf: gegenhoeren.py <Arbeitsordner> [--max=Sekunden] [--loeschen]
Ergebnis in gehoert.json {Stil/Schlüssel: {text, gehoert, treffer, fehlt}}; --loeschen entfernt Patzer, aufnehmen.py nimmt sie dann neu auf."""
import difflib, glob, json, os, re, sys, time
import librosa, numpy as np, torch
from transformers import AutoModelForSpeechSeq2Seq, AutoProcessor
from aufnehmen import pieces, spoken

ONES = "null eins zwei drei vier fünf sechs sieben acht neun zehn elf zwölf dreizehn vierzehn fünfzehn sechzehn siebzehn achtzehn neunzehn".split()
TENS = " . zwanzig dreißig vierzig fünfzig sechzig siebzig achtzig neunzig".split(" ")[1:]
TENS = ["", ""] + TENS[1:]


def number(n):
    if n >= 1000: return str(n)
    if n >= 100: return ("" if n < 200 else ONES[n // 100]) + "hundert" + (number(n % 100) if n % 100 else "")
    if n < 20: return ONES[n]
    one = n % 10
    return TENS[n // 10] if not one else ("ein" if one == 1 else ONES[one]) + "und" + TENS[n // 10]


def plain(text):
    text = re.sub(r"\d+", lambda m: number(int(m[0])), text.lower().replace("+", " plus ").replace("%", " prozent").replace("−", " minus "))
    return re.sub(r"[^a-zäöüß ]", "", re.sub(r"[-–\n]", " ", text)).replace("ß", "ss").split()


def compare(texts, heard):
    """Mehrere Stücke hintereinander gegen das Gehörte. Je Stück: Anteil gleicher Buchstaben und längste Lücke in Buchstaben."""
    parts = ["".join(plain(t)) for t in texts]
    a, b = "".join(parts), "".join(plain(heard))
    blocks = difflib.SequenceMatcher(None, a, b, False).get_matching_blocks()
    out, begin = [], 0
    for part in parts:
        end, same, gap, at_a, at_b = begin + len(part), 0, 0, begin, None
        for m in blocks:
            low, high = max(m.a, begin), min(m.a + m.size, end)
            if low >= high: continue
            same += high - low
            from_b = m.b + low - m.a
            gap = max(gap, low - at_a, from_b - at_b if at_b is not None else 0)
            at_a, at_b = high, from_b + high - low
        out.append((same / max(len(part), 1), max(gap, end - at_a))); begin = end
    extra = len(b) - sum(m.size for m in blocks)
    return out, extra


def is_bad(entry):
    n = len(entry["text"])
    return entry["treffer"] < (0.93 if n > 120 else 0.85 if n > 40 else 0.72) or entry["fehlt"] > (11 if n > 40 else 7)


def main():
    home = sys.argv[1]
    limit = next((float(a[6:]) for a in sys.argv if a.startswith("--max=")), 1e9)
    torch.set_num_threads(int(os.environ.get("KERNE", 12)))
    path = home + "/gehoert.json"
    known = json.load(open(path)) if os.path.exists(path) else {}
    texts = pieces(home)
    todo = []
    for file in glob.glob(home + "/wav/*/*.wav"):
        style, k = file.split("/")[-2], os.path.basename(file)[:-4]
        text = texts[style.split("_")[0]].get(k)
        if text and known.get(f"{style}/{k}", {}).get("stand") != os.path.getmtime(file): todo.append((len(text), file, style, k, text))
    todo.sort()
    processor = AutoProcessor.from_pretrained(home + "/whisper")
    model = AutoModelForSpeechSeq2Seq.from_pretrained(home + "/whisper", dtype=torch.bfloat16)
    start, done, silence = time.time(), 0, np.zeros(int(.7 * 16000), np.float32)
    while todo and time.time() - start < limit:
        # Fenster von höchstens 29 s füllen: Whisper rechnet immer an 30 s, egal wie kurz ein Stück ist.
        windows = []
        while todo and len(windows) < 4:
            window, length = [], 0.0
            while todo and len(window) < 9:
                wav = librosa.load(todo[0][1], sr=16000)[0]; seconds = len(wav) / 16000 + .7
                if window and length + seconds > 29: break
                window.append((todo.pop(0), wav)); length += seconds
                if length > 29: break
            windows.append((window, length))
            if length > 29 or (len(windows) > 1 and todo and todo[0][0] > 480): break
        long = any(length > 29.5 for _, length in windows)
        audio = [np.concatenate([x for _, wav in window for x in (wav, silence)]) for window, _ in windows]
        features = processor(audio, sampling_rate=16000, return_tensors="pt", return_attention_mask=True, **(dict(truncation=False, padding="longest") if long else {}))
        features["input_features"] = features["input_features"].to(model.dtype)
        with torch.inference_mode():
            ids = model.generate(**features, language="de", task="transcribe", **(dict(return_timestamps=True) if long else {}))
        for (window, _), heard in zip(windows, processor.batch_decode(ids, skip_special_tokens=True)):
            results, extra = compare([spoken(e[4]) for e, _ in window], heard)
            for ((_, file, style, k, text), _), (same, gap) in zip(window, results):
                known[f"{style}/{k}"] = {"text": text, "gehoert": heard.strip(), "treffer": round(same, 3), "fehlt": gap, "zuviel": extra, "stand": os.path.getmtime(file)}
                done += 1
        json.dump(known, open(path + ".tmp", "w"), ensure_ascii=False, indent=1); os.replace(path + ".tmp", path)
        print(f"{done} gehört, noch {len(todo)}, {(time.time() - start) / 60:.1f} min", flush=True)
    bad = {k: e for k, e in known.items() if is_bad(e)}
    print(f"{len(known)} gehört, {len(bad)} auffällig, {done} neu in {time.time() - start:.0f} s, {len(todo)} übrig")
    for k, e in sorted(bad.items(), key=lambda x: x[1]["treffer"])[:40]: print(k, e["treffer"], e["fehlt"], "|", e["text"][:110].replace("\n", " "), "=>", e["gehoert"][:110])
    if "--loeschen" in sys.argv and not todo:
        for k in bad:
            if os.path.exists(f"{home}/wav/{k}.wav"): os.remove(f"{home}/wav/{k}.wav")
            known.pop(k)
        json.dump(known, open(path, "w"), ensure_ascii=False, indent=1)


if __name__ == "__main__": main()
