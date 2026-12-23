# Stato del progetto

Aggiornato: 2026-12-23.
**Fase: capitolo I integrato (M6R-B0, B1, B2, C) consegnato, in attesa del giudizio del produttore.** Non avviare M7 né ampliare il mondo prima di quel giudizio.

## M6R-B0/B1/B2/C — capitolo I
**Avvio:** `builds\M6R-Capitolo1\ProjectArrakis-M6R-Capitolo1.exe`, con il file `.pck` accanto. Dal sorgente: `tools\m6r\play.ps1`.

| Blocco | Contenuto | Evidenze |
|---|---|---|
| B0 | animazioni da cattura di movimento, piede bloccato, salita sul mezzo senza compenetrazioni | [QA](m6r_b0/QA.md), [prima e dopo](m6r_b0/prima_dopo.mp4) |
| B1 | vermi autonomi attirati dal rumore, cavalcata, due specie di fauna, quattro personaggi | [QA](m6r_b1/QA.md) |
| B2 | cinque quest, HUD, mappa, salvataggi, attività facoltativa, italiano e inglese | [QA](m6r_c/QA.md) |
| C | suono spaziale, voci, musica originale, due cinematiche saltabili | [QA](m6r_c/QA.md), [video](m6r_c/capitolo1.mp4) |

Prove: 22 su 22 superate per M6R, 14 suite su 14 per la v0.6. Prestazioni, memoria e **limiti noti** sono nel [QA del capitolo](m6r_c/QA.md). I principali: durata umana non misurata, audio mai giudicato a orecchio, tempesta sotto i 60 fps a 1080p, build macOS mai avviata.

### Prossima attività
Raccogliere il giudizio del produttore sul capitolo: animazioni, voci, suono, ritmo e durata.

---

## M6R-A — prova artistica
**Avvio:** `builds\M6R\ProjectArrakis-M6R-A.exe`, con il file `.pck` accanto. Dal sorgente: `tools\m6r\play.ps1`.

**Evidenze** in [docs/m6r](m6r/): sei viste 1080p, [confronto con la v0.6](m6r/confronto_v06_m6r.jpg), [prove degli asset](m6r/prove_asset.jpg), [video di 46 s](m6r/M6R-A_gameplay.mp4). Tutte catturate dal motore. Il video usa comandi simulati e la camera di gioco.

### Contenuto
- **Settore di 512 m:** dune, canyon, rifugio, orizzonte fino a 6 km, 374 rocce da 8 scansioni, tre luci (giorno, tramonto, tempesta).
- **Narem**, 35.104 triangoli: abiti simulati come tessuto, atlante 2K, scheletro, dieci animazioni (cammino, corsa, salita, discesa, andatura irregolare, attesa, guida, salto).
- **Mezzo**, 50.388 triangoli con quattro ruote, oltre il budget indicativo di 40 mila: battistrada modellato, sospensioni visibili, volante mobile, polvere, solchi, deriva lieve.
- **Verme**, 118 m, 33.664 triangoli: un solo corpo su 40 ossa, cumulo di sabbia che lo segue, polvere, ombra. Attraversa il corridoio a tempo o con il tasto N.
- **Pipeline nuova:** Blender 4.5 LTS da riga di comando, scansioni e materiali CC0, dettaglio cotto da mesh dense. Nessuna primitiva assemblata come asset definitivo. Generatori in `tools/m6r/`, fonti in [SOURCES.md](../assets/m6r/SOURCES.md).

### Verifiche
Eseguite sull'eseguibile esportato, tutte superate:

| Prova | Risultato |
|---|---|
| Slittamento del piede in appoggio | cammino 2–10%, corsa 18–23%, irregolare 1% della velocità |
| Ruote a terra | scarto massimo 12 cm in corsa, 4 cm da fermo su pendio in 8 direzioni |
| Rocce appoggiate | 0 sospese su 374 |
| Salita e discesa dal mezzo, porta del rifugio, luci, passaggio del verme | superate |

Regressione v0.6: 14 suite su 14 superate; eseguibile v0.6 riesportato e avviato. Il suo preset esclude i file M6R. Verifica asset superata: 210 file, 147 MB.

### Prestazioni
Intel Graphics integrata, 1920×1080, qualità media, un run da 10 s per scena, prima dell'ultimo ritocco agli abiti di Narem. p95 in millisecondi:

| Scena | Mobile, build release | Compatibility, da editor | v0.6 media (Compatibility) |
|---|---|---|---|
| A piedi | 12,5 | 39,0 | 17,9 |
| Guida | 13,2 | 41,2 | 18,3 |
| Verme | 12,7 | 38,1 | 18,6 (cavalcata) |
| Tempesta | **21,2** | 49,2 | — |

- **Scelta: renderer Mobile (Vulkan)** solo per M6R, perché offre cielo, ombre e toni migliori e tempi più regolari. La v0.6 resta su Compatibility.
- A 720p con qualità bassa, misurata prima delle ultime correzioni: p95 fra 4,9 e 8,8 ms.
- **La tempesta a 1080p non raggiunge i 60 fps** su questa GPU. GTX 1650 e M1 non erano disponibili.
- **RAM: 1.189 MB, contro 417 MB della v0.6.** Da ridurre dopo l'approvazione.
- Dimensione della build: 273 MB, sotto il limite di 500.

### Limiti noti
- Nessun suono: l'audio appartiene a M6R-C.
- Il verme non percepisce né attacca: l'ecologia appartiene a M6R-B. L'andatura irregolare è solo un'animazione.
- Narem è il soggetto meno rifinito da vicino: volto coperto, pieghe rigide, dita ferme.
- L'interno del rifugio non è accessibile.
- La tempesta è soprattutto foschia e veli di sabbia; le raffiche sono poco leggibili.
- Il confronto con la v0.6 è per soggetto, non alla stessa inquadratura: i due mondi hanno geografie diverse.
- La sandbox M6R non è stata esportata né provata per macOS.
- Nessuna persona l'ha ancora giocata.

---

# Baseline v0.6 (commit c9f7392)
Feedback del produttore: grafica e modelli inaccettabili, nessun verme avvistato durante la guida, atmosfera, voci, musica e cinematiche inaccettabili; cavalcata non valutata. Vedi [M6R_CREATIVE_REWORK.md](M6R_CREATIVE_REWORK.md). Misure e PASS qui sotto riguardano la tecnica, non la qualità creativa.
## Avvio rapido
Apri `builds\Windows\ProjectArrakis.exe`, tenendo `ProjectArrakis.pck` nella stessa cartella. Le build non sono nel repository: da un clone si creano con `tools\godot.ps1 export` (vedi [README](../README.md)).

## Milestone
- **Completate:** M0 setup, M1 camminare, M2 guida, M3 minaccia, M4 cavalcata, M5 storia.
- **Respinta:** M6 demo; serve revisione M6R e nuova approvazione. Avvio su Mac non ancora eseguito.
- **Non iniziate:** M7–M10, da approvare dopo M6.

## Funzionalità implementate
- **Mondo:** terreno deterministico a chunk con tre livelli di dettaglio, sette luoghi narrativi, 18 affioramenti sicuri, confini naturali, sei atmosfere e tempesta.
- **Personaggio:** camminata, corsa con fiato, salto, scavalcamento, salute, acqua, camera con collisione.
- **Mezzo:** guida arcade, aderenza diversa su sabbia e roccia, ribaltamento e reset.
- **Verme:** reazione alle vibrazioni, ricerca, avvicinamento sotto la sabbia, emersione, inseguimento, attacco con preavviso, ritiro.
- **Cavalcata:** segnalatore, aggancio al fianco, sterzo e andatura liberi, stabilità, presa, discesa, caduta con ripristino.
- **Storia:** capitolo I in 22 passi, 45 battute doppiate in italiano e inglese, due cinematiche in-engine saltabili, nave e titolo durante la cavalcata, esplorazione libera finale.
- **Sistema:** salvataggi atomici con backup, menu, pausa, mappa, bussola, sottotitoli scalabili, tre preset grafici, rimappatura di tastiera e controller.

## Ambiente
- Godot 4.8.stable.official.6b1d9928d, renderer Compatibility (OpenGL 3.3), fisica Jolt. Binario e template verificati con SHA-512.
- Windows 11 Pro 26300, Intel Core Ultra 7 255U, 15,5 GB RAM, Intel Graphics integrata (driver 32.0.101.9028).
- Seed del mondo: 48104. Mappa 2×2 km, area giocabile circa 1,76×1,76 km.
- Git Bash non si avvia su questa macchina: gli strumenti usano PowerShell.

## Gate

| Gate | Esito | Evidenza | Non eseguito |
|---|---|---|---|
| M0 setup | PASS | import e suite `core` da clone pulito; la fixture negativa fa fallire il runner | |
| M1 camminare | PASS | bordi dei chunk identici per ogni LOD, 7,5 chunk andata e ritorno senza buchi, 10 minuti simulati senza cadute | |
| M2 guida | PASS | 10 ingressi/uscite, reset manuale e automatico, pausa, viaggio fra due luoghi | controller fisico (provato con eventi simulati); perdita di focus reale |
| M3 minaccia | PASS | 3 prove: comparsa a 237 m e circa 12 s di preavviso; roccia sicura; ritiro; checkpoint; tempesta | |
| M4 cavalcata | PASS | 3 rotte diverse, curve opposte, andatura 9–24 m/s, presa, discesa, caduta e ripristino, 4 minuti contro rocce e confini | |
| M5 storia | PASS | storia completa due volte (con e senza salti), titolo con sterzo attivo, ripristino di ogni passo, salvataggio corrotto | ascolto umano di voci e musica |
| M6 demo | PARZIALE | build Windows installata in una cartella nuova: storia completa in inglese; export macOS creato; verifica asset | build Mac su un Mac; partita di una persona; preset medio sull'hardware di riferimento |

"Bot" indica un giocatore automatico che usa le azioni di input reali e orienta la camera. Le suite girano senza finestra, a passo fisso di 60 Hz. L'aspetto è stato controllato su screenshot catturati dal gioco, in finestra.

### Ultima regressione
2026-12-23, 69 secondi, tutte superate: `core`, `streaming`, `player`, `walk10`, `vehicle`, `worm`, `ride1`, `ride2`, `ride3`, `rideedge`, `ui`, `story`, `replay`, più `negative`, che deve fallire. Verifica asset superata: 124 file, 6,1 MB. Avvio e chiusura in finestra della build Windows riusciti.

## Prestazioni
Build release Windows, sincronia verticale e limite FPS disattivati, seed 48104. I valori del preset basso sono i peggiori fra i tre run.

| Preset | Percorso | FPS medi | p50 ms | p95 ms | p99 ms | Massimo ms |
|---|---|---|---|---|---|---|
| Basso 1280×720 | a piedi | 309 | 2,7 | 7,4 | 12,3 | 27,0 |
| Basso 1280×720 | guida | 287 | 2,9 | 7,8 | 13,4 | 33,8 |
| Basso 1280×720 | cavalcata in tempesta | 268 | 3,2 | 7,1 | 14,4 | 36,4 |
| Medio 1920×1080 | a piedi | 159 | 5,2 | 17,9 | 20,5 | 22,6 |
| Medio 1920×1080 | guida | 142 | 5,6 | 18,3 | 23,2 | 36,7 |
| Medio 1920×1080 | cavalcata in tempesta | 127 | 6,6 | 18,6 | 24,7 | 37,9 |

- **Basso: PASS.** Protocollo completo: riscaldamento 30 s sul primo run e 5 s sui successivi, tre run da 120 s per percorso. Obiettivo p95 ≤ 33,3 ms.
- **Medio: non validato.** Un solo run da 15 s per percorso, su GPU integrata. Il p95 supera di poco i 16,7 ms fissati per GTX 1650 o M1, che non erano disponibili.
- Nessun blocco oltre 250 ms in queste misure. In un precedente run rapido dall'editor c'era stato un singolo picco di 451 ms in guida, non più ripetuto; causa non accertata.
- RAM di processo, picco: 353 MB (basso), 417 MB (medio). Memoria video: 30 e 72 MB. Draw call medie: al massimo 145 e 192. Triangoli medi: al massimo 119 mila e 149 mila.

## Durata
Il bot, che conosce la strada e non esita, completa la storia in 11,1 minuti ascoltando i dialoghi. L'obiettivo di 15–25 minuti per una persona è plausibile ma **non misurato**.

## Build
- `builds/Windows/ProjectArrakis.exe` con `ProjectArrakis.pck` accanto: circa 111 MB. Non firmata.
- `builds/macOS/ProjectArrakis.zip`: 64 MB, universale, firma ad hoc, non notarizzata, **mai avviata su un Mac**.

## Scelte tecniche rispetto alle specifiche
- **Mezzo cinematico** invece di rigid body: comportamento ripetibile e nessun ribaltamento casuale. Il ribaltamento avviene solo su pendenze laterali estreme.
- **Animazioni procedurali** su rig gerarchico invece di AnimationTree: nessuna clip esterna da mantenere e fusione continua fra le pose.
- **Modelli costruiti all'avvio** da codice invece di file GLB: seed unico, pacchetto dati di 6 MB.
- **Cielo a cupola** invece di Sky: evita di ricalcolare la radianza a ogni cambio di palette.
- **Giro dell'acqua e segnalatore in tre pezzi**: battute e attività minori aggiunte per la durata, coerenti con la story bible. Nuovi nomi provvisori: Mirsa e Dorel.

## Problemi residui
- Nessun crash, softlock o perdita di salvataggi nota nel percorso provato.
- Picco isolato di 451 ms in guida, visto una volta e non più ripetuto: causa non accertata.
- La build Windows non è firmata: SmartScreen può mostrare un avviso.
- Le voci italiane di Narem, Iram e Dorel nascono dallo stesso modello con tono diverso, a 16 kHz: la qualità è inferiore a quella di Tessa.
- I personaggi non muovono le labbra e i volti sono molto semplici.
- Il combattimento non è presente: le specifiche lo indicano come opzionale per la demo.
- La mappa si apre in tempo reale, senza mettere in pausa il mondo.
- `tools/godot.sh` non è mai stato provato.

## Comandi eseguiti
`tools\godot.ps1` con `import`, `test`, `shots`, `check`, `export`, `bench rapido`; benchmark completo sulla build release con `--qa=bench --cfg=low`.
