# Fonti degli asset M6R-A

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

## Lavoro originale del progetto

| Percorso | Generatore |
|---|---|
| `sector/*`, `rocks/walls.glb` | `sector.py`, `scatter.py`, `rocks.py`: dune, canyon, increspature, ombre |
| `narem/*` | `narem_build.py`, `narem_game.py`: abiti simulati come tessuto, protezioni, scheletro, pesi, animazioni |
| `rover/*` | `rover_build.py`: carrozzeria, telaio, pneumatici, sospensioni |
| `worm/*` | `worm_build.py`: corpo scolpito e 40 ossa |
| `refuge/refuge.glb` | `refuge_build.py`: muratura, tende, corde |
| `fx/*`, `shaders/*` | `fx.py` e shader scritti a mano |

Tutti i generatori sono in `tools/m6r/`. Strumento: Blender 4.5.18 LTS (GPL, solo sviluppo, non distribuito).