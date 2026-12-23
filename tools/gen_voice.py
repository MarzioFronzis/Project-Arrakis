"""Doppiaggio sintetico IT/EN offline con Piper, da data/dialogue.json.
Uso: .tools/venv/Scripts/python tools/gen_voice.py [it|en]   (rigenera solo le battute mancanti; --all per tutte)
Le voci sono generiche; il tono e' alterato per distinguere i personaggi."""
import json
import os
import subprocess
import sys
import wave

from piper_tts import PiperVoice, SynthesisConfig

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")
VOICES = os.path.join(ROOT, ".tools", "voices")
# personaggio -> modello, parlante, fattore di tono, lentezza
CAST = {
    "it": {"narem": ("it_IT-riccardo-x_low", None, 1.07, 1.02), "tessa": ("it_IT-paola-medium", None, 0.97, 1.05), "iram": ("it_IT-riccardo-x_low", None, 0.86, 1.10), "mirsa": ("it_IT-paola-medium", None, 1.10, 1.08), "dorel": ("it_IT-riccardo-x_low", None, 0.95, 1.06)},
    "en": {"narem": ("en_GB-vctk-medium", "p226", 1.05, 1.02), "tessa": ("en_GB-vctk-medium", "p225", 0.95, 1.05), "iram": ("en_GB-vctk-medium", "p245", 0.86, 1.10), "mirsa": ("en_GB-vctk-medium", "p228", 1.04, 1.08), "dorel": ("en_GB-vctk-medium", "p232", 0.96, 1.06)},
}


def main():
    with open(os.path.join(ROOT, "data", "dialogue.json"), encoding="utf-8") as f:
        lines = json.load(f)["lines"]
    langs = [a for a in sys.argv[1:] if a != "--all"] or ["it", "en"]
    cache = {}
    for lang in langs:
        out = os.path.join(ROOT, "assets", "audio", "voice", lang)
        for lid, e in lines.items():
            if "--all" not in sys.argv and os.path.exists(os.path.join(out, lid + ".ogg")):
                continue
            model, spk, pitch, slow = CAST[lang][e["speaker"]]
            if model not in cache:
                cache[model] = PiperVoice.load(os.path.join(VOICES, model + ".onnx"))
            v = cache[model]
            sid = v.config.speaker_id_map[spk] if spk else None
            tmp = os.path.join(out, lid + ".wav")
            with wave.open(tmp, "wb") as w:
                v.synthesize_wav(e[lang], w, syn_config=SynthesisConfig(speaker_id=sid, length_scale=slow * pitch))
            sr = v.config.sample_rate
            fx = f"asetrate={int(sr * pitch)},aresample=44100,silenceremove=start_periods=1:start_threshold=-50dB"
            if e.get("style") == "radio":
                fx += ",highpass=f=320,lowpass=f=3000,acompressor=threshold=-22dB:ratio=4"
            else:
                fx += ",highpass=f=70,aecho=0.9:0.5:38:0.10"
            fx += ",loudnorm=I=-18:TP=-2:LRA=9,aresample=44100"
            subprocess.run(["ffmpeg", "-y", "-v", "error", "-i", tmp, "-af", fx, "-map_metadata", "-1", "-ac", "1",
                            "-c:a", "libvorbis", "-q:a", "4", os.path.join(out, lid + ".ogg")], check=True)
            os.remove(tmp)
        print(lang, len(lines), "battute")


main()
