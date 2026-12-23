# Fonti degli asset M6R

Consultate e scaricate il 2026-12-23. Nessun asset proviene da film o giochi. Gli scaricamenti Poly Haven sono verificati con MD5 da `tools/m6r/fetch_cc0.py`; gli originali restano in `.tools/src`, fuori dal repository.

## Materiale di terzi

**Poly Haven**, licenza CC0 (https://polyhaven.com/license). L'attribuzione non è richiesta: la riportiamo per tracciabilità.

| Risorsa | Autori | Uso | Modifiche |
|---|---|---|---|
| Namaqualand Cliff 01 | Jenelle van Heerden, Rico Cilliers | base delle pareti | vertici saldati, riduzione poligoni, palette comune |
| Namaqualand Cliff 02, Mountainside | Dario Barresi, Rico Cilliers | base delle pareti | come sopra |
| Namaqualand Boulder 02 | Greg Zaal, Rico Cilliers | massi | come sopra |
| Namaqualand Boulder 03, 05 | Jenelle van Heerden, Dario Barresi | massi, detriti | come sopra |
| Namaqualand Boulder 04 | Jenelle van Heerden | massi | come sopra |
| Namaqualand Boulder 06 | Greg Zaal, Jenelle van Heerden | detriti | come sopra |
| Metal Jerrycan | Sean Buckley | tanica del rifugio | riduzione, tinta |
| Ceramic Vase 02 | James Ray Cock | giare | scala, tinta |
| Dense Sand | Dimitrios Savva | grana della sabbia | combinata con increspature generate |
| Gravelly Sand, Rock Face 03 | Dario Barresi (Rock Face con Rico Cilliers) | pietrisco, pareti | palette comune |
| Cliff Side | James Ray Cock, Jenelle van Heerden, Dario Barresi | pareti | palette comune |
| Clay Plaster | Amal Kumar | muratura | tinta, sabbia, occlusione |
| Hessian 380, Rough Linen, Caban | colormass, Rico Cilliers | stoffe | cotte negli atlanti o proiettate |
| Brown Leather, Green Metal Rust, Rusty Metal 02 | Rob Tuytel | cuoio, vernice, metallo | cotti negli atlanti |
| Qwantani, Qwantani Sunset (Pure Sky) | Greg Zaal, Jarod Guest | cieli di giorno e tramonto | rotazione, foschia, esposizione |
| Kloofendal Misty Morning (Pure Sky) | Greg Zaal | cielo di tempesta | desaturazione, foschia |

**Blender Studio, Human Base Meshes v1.4.1**, CC0 (https://www.blender.org/download/demo-files/): sola anatomia di partenza di Narem, visibile soprattutto nelle mani.

**OpenGameArt**, tutte dichiarate CC0 dagli autori sulle rispettive pagine (https://opengameart.org/content/...). Lavorate da `tools/m6r/sound_build.py` in `sound/*.ogg`.

| Pagina | Autore | Uso |
|---|---|---|
| mild-wind-background-noise | Bashar3A (Skirmish.io) | vento, gola, tempesta, rombo del verme (rallentato) |
| short-wind-sound | remaxim | fruscio della salita in groppa |
| fantozzis-footsteps-grasssand-stone | Fantozzi, caricato da qubodup | passi su sabbia e roccia, sabbia smossa |
| racing-car-engine-sound-loops | domasx2, da una registrazione di pubblico dominio | motore |
| cc0-deep-monster-roar | trazzz123 | voce del verme |
| 80-cc0-creature-sfx | rubberduck | scarabei e sferze |

**Kokoro-82M** (https://huggingface.co/hexgrad/Kokoro-82M), modello e voci Apache-2.0, eseguito in locale con `kokoro-onnx` (MIT): dialoghi in `voice/`, generati da `tools/m6r/voice_build.py`. Voci sintetiche del modello, da sole o come media di due timbri; nessuna persona imitata. Il modello non e' distribuito con il gioco.

**CMU Graphics Lab Motion Capture Database** (http://mocap.cs.cmu.edu), conversione BVH di Bruce Hahne: riprese di movimento umano, uso libero anche commerciale. `narem/motion.bin` ne contiene una versione riadattata allo scheletro di Narem con `motion.py`. Riprese: 02_01, 02_03, 09_01, 104_06, 13_35, 13_39, 16_05, 16_08, 16_11, 16_12, 16_15, 16_16, 16_17, 16_18, 16_19, 16_20, 16_21, 16_33, 16_34, 16_35, 16_36, 16_37, 16_38, 16_39, 16_40, 16_41, 16_42, 16_43, 16_44, 16_48, 16_49, 16_51, 16_53, 16_55, 16_57, 35_01, 38_04, 40_10, 62_01, 69_13, 69_16, 69_18, 69_73, 75_01, 77_01, 77_30, 77_32, 77_34, 79_38, 80_08, 82_02, 82_08, 86_09.

> The data used in this project was obtained from mocap.cs.cmu.edu. The database was created with funding from NSF EIA-0196217.

## Lavoro originale del progetto

| Percorso | Generatore |
|---|---|
| `sector/*`, `rocks/walls.glb` | `sector.py`, `scatter.py`, `rocks.py`: dune, canyon, increspature, ombre |
| `narem/*` | `narem_build.py`, `narem_game.py`: abiti simulati come tessuto, protezioni, scheletro, pesi, animazioni |
| `rover/*` | `rover_build.py`: carrozzeria, telaio, pneumatici, sospensioni |
| `worm/*` | `worm_build.py`: corpo scolpito e 40 ossa |
| `refuge/refuge.glb` | `refuge_build.py`: muratura, tende, corde |
| `things/*` | `things_build.py`: fauna, relitto, cisterne, segnalatore, nave |
| `sound/music_*` | `sound_build.py music`: composizione originale, corde e tamburo per modello fisico |
| `fx/*`, `shaders/*` | `fx.py` e shader scritti a mano |

Tutti i generatori sono in `tools/m6r/`. Strumento: Blender 4.5.18 LTS (GPL, solo sviluppo, non distribuito).