# Project Arrakis — Before the Empire
Progetto personale sperimentale, fan game non ufficiale di Dune. Non affiliato né approvato dai titolari del franchise. Titolo di lavoro, non un prodotto distribuito.

## Visione
Action adventure single-player offline, terza persona, campagna lineare nel mondo aperto desertico di Arrakis, in una remota epoca precedente alla vicenda principale. Esplorazione, guida arcade, creature colossali cavalcabili, progressiva occupazione industriale per la spezia. Estetica originale retro-cinematografica PS2/PS3, leggibile e leggera. Tono maturo, serio, misterioso. Windows e macOS.

## Stato
La demo v0.6 è stata respinta sul piano artistico. È pronta la prova M6R-A, una piccola zona ricostruita da zero, in attesa di giudizio. Risultati, misure e limiti: [docs/STATUS.md](docs/STATUS.md). La campagna completa è una prospettiva, non una promessa.

## Prova artistica M6R-A
![Rifugio](docs/m6r/2_rifugio.jpg)

Apri `builds\M6R\ProjectArrakis-M6R-A.exe`. Serve una scheda grafica con Vulkan. [Video](docs/m6r/M6R-A_gameplay.mp4), [confronto con la v0.6](docs/m6r/confronto_v06_m6r.jpg).

| Tasto | Azione |
|---|---|
| WASD, mouse, Shift, Spazio | movimento, camera, corsa, salto o freno |
| C | andatura irregolare |
| E, R | sali o scendi dal mezzo, raddrizzalo |
| 1, 2, 3 | giorno, tramonto, tempesta |
| N | richiama il passaggio del verme |
| H, Esc | mostra i comandi, pausa |

Per ricreare la build: `Godot --headless --path . --export-release "Windows M6R" builds/M6R/ProjectArrakis-M6R-A.exe`.

## Giocare alla v0.6
Apri `builds\Windows\ProjectArrakis.exe`. La cartella `builds` non è nel repository: per crearla usa il comando `export` qui sotto.

| Azione | Tastiera e mouse | Controller |
|---|---|---|
| Movimento, guida, cavalcata | WASD | stick sinistro |
| Camera | mouse o frecce | stick destro |
| Corsa | Shift | L3 |
| Salto, freno, presa sul verme | Spazio | A |
| Interagisci, sali, scendi | E | X |
| Raddrizza il mezzo | R | Y |
| Salta dialogo o scena | Invio | B |
| Mappa | M | Back |
| Pausa | Esc | Start |

I comandi si possono cambiare in Impostazioni → Comandi.

## Sviluppo
Motore: **Godot 4.8-stable standard**, renderer Compatibility. Da PowerShell, nella cartella del progetto:

```
powershell -ExecutionPolicy Bypass -File tools\godot.ps1 <comando>
```

| Comando | Effetto |
|---|---|
| `setup` | scarica Godot in `.tools/`, ne verifica la checksum e importa il progetto |
| `play` / `editor` | avvia il gioco o l'editor |
| `test` | esegue tutte le suite in parallelo; `test worm,ui` ne esegue alcune |
| `shots` | salva screenshot in `test-results/shots` |
| `bench` | protocollo completo di `docs/TESTING.md`; `bench rapido` dura circa due minuti |
| `check` | verifica registro, voci e livelli degli asset |
| `export` | crea le build Windows e macOS |

- `export` richiede i template ufficiali 4.8-stable in `.tools/godot/editor_data/export_templates/4.8.stable`.
- `check` e i generatori `tools/gen_*.py` richiedono Python in `.tools/venv` con `piper-tts` e `numpy`, più `ffmpeg`. Servono solo per rigenerare gli asset, non per giocare.

## Documenti
- [CLAUDE.md](CLAUDE.md): regole operative persistenti.
- [MASTER_PROMPT.md](MASTER_PROMPT.md): mandato iniziale.
- [Game design](docs/GAME_DESIGN.md), [Story bible](docs/STORY_BIBLE.md), [Art direction](docs/ART_DIRECTION.md).
- [Specifiche](docs/TECHNICAL_SPEC.md), [Asset pipeline](docs/ASSET_PIPELINE.md), [Roadmap](docs/ROADMAP.md), [Testing](docs/TESTING.md).
- [Stato e risultati](docs/STATUS.md), [Fonti degli asset](assets/ASSET_SOURCES.md).

## Ruoli e proprietà
Proprietario: approvazione creativa e prova. ChatGPT: direzione creativa/spec. Claude Code: implementazione e QA. GitHub: fonte condivisa. Nessuna comunicazione automatica garantita fra gli agenti.
Il progetto va considerato personale: non pubblicare/distribuire build o asset del franchise senza autorizzazioni appropriate; anche l'accesso gratuito non equivale a licenza. Repository pubblica al momento dell'inizializzazione: evitare dati personali, materiali riservati e asset non autorizzati. Nomi e lore separati da codice e asset. Tutti i modelli, dialoghi, mappe, musiche e animazioni devono essere originali o legalmente utilizzabili; non replicare scene o opere esistenti.
