# Registro delle fonti

Gli asset v0.6 sono stati generati il 2026-12-23 per questo progetto. Gli asset M6R-A usano anche librerie CC0. Nessun asset proviene da film o giochi. Verifica automatica: `tools\godot.ps1 check`.

| Percorso | Autore / generatore | Sorgente | Licenza e condizioni | Stato |
|---|---|---|---|---|
| `assets/m6r/*` | generatori in `tools/m6r/` | originale più scansioni CC0 | dettaglio in [m6r/SOURCES.md](m6r/SOURCES.md) | verificato in-engine |
| `assets/icon.svg` | Claude Code, scritto a mano | originale | del progetto | verificato |
| `assets/shaders/*` | Claude Code | originale | del progetto | verificato |
| `assets/textures/*` | `tools/gen_textures.py`, seed 48104 | sintesi numerica originale | del progetto | verificato in-engine |
| `assets/audio/ambience/*` | `tools/gen_audio.py`, seed 48104 | sintesi originale | del progetto | livelli verificati |
| `assets/audio/sfx/*` | `tools/gen_audio.py`, seed 48104 | sintesi originale | del progetto | livelli verificati |
| `assets/audio/music/*` | `tools/gen_audio.py`, seed 48104 | composizione algoritmica originale | del progetto | livelli verificati, ascolto umano da fare |
| `assets/audio/voice/it/*` | `tools/gen_voice.py`, Piper 1.9.2 | testi in `data/dialogue.json` | vedi sotto | livelli verificati, ascolto umano da fare |
| `assets/audio/voice/en/*` | `tools/gen_voice.py`, Piper 1.9.2 | testi in `data/dialogue.json` | vedi sotto | livelli verificati, ascolto umano da fare |

Nella v0.6 modelli 3D, personaggi, mezzo, verme e nave non sono file: vengono costruiti all'avvio da `scripts/world/props.gd`, `scripts/world/mesh_kit.gd` e `scripts/actors/`.

## Voci sintetiche

Nessuna clonazione né imitazione di interpreti: voci generiche con tono alterato. Motore e modelli servono solo a generare i file e non sono distribuiti con il gioco.

| Voce | Personaggi | Dataset | Licenza del dataset |
|---|---|---|---|
| it_IT-paola-medium | Tessa, Mirsa | OHF-Voice voice-datasets | CC0 |
| it_IT-riccardo-x_low | Narem, Iram, Dorel | M-AILABS Speech Dataset | permissiva: uso e ridistribuzione consentiti, anche commerciali, con avviso di copyright per i dati sorgente. Testo letto da una copia d'archivio, perché il sito originale non era raggiungibile |
| en_GB-vctk-medium (p225, p226, p228, p232, p245) | tutti | CSTR VCTK Corpus 0.92, Università di Edimburgo | CC BY 4.0: attribuzione presente nei Crediti |

- Motore: [Piper](https://github.com/OHF-Voice/piper1-gpl), GPL-3.0, solo strumento di sviluppo.
- Modelli: [piper-voices](https://huggingface.co/rhasspy/piper-voices).
- Paola e VCTK sono rifiniti a partire da un modello addestrato su Hi-Fi TTS, secondo le rispettive schede.

## Motore

Godot Engine 4.8-stable, licenza MIT. Binari ufficiali verificati con SHA-512.
