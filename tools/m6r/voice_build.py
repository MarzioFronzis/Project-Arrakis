"""Doppiaggio IT/EN offline con Kokoro-82M (Apache-2.0). Ogni personaggio ha un timbro proprio, ottenuto dalle voci del modello
o dalla media di due di esse: nessuna alterazione di tono, nessuna imitazione di persone.
Uso: python tools/m6r/voice_build.py [--sample]   -> assets/m6r/voice/<lingua>/<battuta>.ogg"""
import json
import os
import subprocess
import sys
import numpy as np
import soundfile as sf
from kokoro_onnx import Kokoro

D = ".tools/voices/kokoro/"
CAST = {
    "it": {"narem": ([("im_nicola", .5), ("em_alex", .5)], .98), "tessa": ([("if_sara", .6), ("bf_emma", .4)], .93), "iram": ([("im_nicola", .55), ("bm_lewis", .45)], .82),
           "mirsa": ([("if_sara", .6), ("af_heart", .4)], .92), "dorel": ([("im_nicola", 1.)], .95)},
    "en": {"narem": ([("bm_fable", 1.)], .98), "tessa": ([("bf_emma", 1.)], .93), "iram": ([("bm_lewis", 1.)], .84), "mirsa": ([("bf_isabella", 1.)], .92), "dorel": ([("bm_george", 1.)], .95)},
}
SAMPLE = ["n_2", "t_4", "i_6"]


def main():
    base = json.load(open("data/dialogue.json", encoding="utf-8"))["lines"]
    m = json.load(open("data/m6r.json", encoding="utf-8"))
    lines = {**base, **m["lines"]}
    used = sorted({x for s in m["sequences"].values() for x in s})
    k = Kokoro(D + "kokoro-v1.0.onnx", D + "voices-v1.0.bin")
    for lang in ("it", "en"):
        out = "assets/m6r/voice/" + lang
        os.makedirs(out, exist_ok=True)
        for i in (SAMPLE if "--sample" in sys.argv else used):
            e = lines[i]
            mix, sp = CAST[lang][e["speaker"]]
            v = sum(k.get_voice_style(n) * w for n, w in mix).astype(np.float32)
            a, sr = k.create(e[lang], voice=v, speed=sp, lang="it" if lang == "it" else "en-gb")
            sf.write(".tools/work/line.wav", a, sr)
            fx = "silenceremove=start_periods=1:start_threshold=-48dB,areverse,silenceremove=start_periods=1:start_threshold=-48dB,areverse,"
            fx += "highpass=f=300,lowpass=f=3200,acompressor=threshold=-20dB:ratio=4" if e.get("style") == "radio" else "highpass=f=65,equalizer=f=3200:t=q:w=1:g=1.5"
            fx += ",loudnorm=I=-18:TP=-2:LRA=8,aresample=44100,apad=pad_dur=0.12"
            subprocess.run(["ffmpeg", "-y", "-v", "error", "-i", ".tools/work/line.wav", "-af", fx, "-map_metadata", "-1", "-ac", "1", "-c:a", "libvorbis", "-q:a", "5", f"{out}/{i}.ogg"], check=True)
        print(lang, len(os.listdir(out)), flush=True)


main()