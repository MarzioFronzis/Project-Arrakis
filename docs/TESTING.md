# Piano QA e criteri di accettazione
## Automazione
Creare runner headless con assert, exit code non-zero, fixture seed e log; smoke import Godot, caricamento menu/world, gameplay logic; test puliti ripetibili da clone. Non aspettarsi prove di rendering/headless come benchmark GPU. Su macchina con display verificare screenshot/video locale e giocare demo; se agente non può guidare GUI, fornire checklist utente e dichiarare non eseguito. Report per commit, OS/GPU/CPU/RAM/versione Godot, preset/risoluzione, seed, durata, risultati e limiti.
## Matrice
| Gate | Test obbligatori |
|---|---|
| M0 | import progetto da clone, assenza errori parser, runner funziona e fallisce su fixture negativa |
| M1 | stesso seed→stesse quote/POI; bordi identici; attraversa 6 chunk avanti/indietro; collisioni e camera, frame spike; respawn su roccia |
| M2 | ingresso/uscita 10 volte; reset ribaltamento; guida massima velocità attraversa chunk; mouse/controller, cambio focus e pausa |
| M3 | vibrazione aumenta in guida; verme reagisce, scia anticipa, rocce proteggono; quiete/cooldown; tempesta non blocca missioni; checkpoint |
| M4 | chiamata ripetibile; aggancio valido/non valido; A/D causalmente cambia rotta, W/S cambia velocità; curva continua e stabilità; discesa/errore/reset; nessun controllo doppio; 3 rotte e streaming |
| M5 | 3 obiettivi dall'inizio al titolo, cinematiche skippabili senza saltare flag, controllo durante titolo in cavalcata; TTS IT/EN e sottotitoli; save/continue nuovo e corrotto; pausa e mappa |
| M6 | regressione M0–5, avvio export Windows e Mac dove disponibile, install pulita e offline, controller e rimappatura, benchmark, verifica asset manifest |
## Benchmark
Scena/schedule ripetibile seed fisso, preset low 720p e medium 1080p, riscaldamento 30 s, tre run >=120 s ciascuno: percorso a piedi, guida veloce e cavalcata con tempesta. Registrare p50/p95/p99 frame time, FPS medio e min/1% low se misurabile, RSS picco, draw call/triangoli e dimensione build; hardware e driver. Target p95 <=33.3ms (low, integrata), <=16.7ms (medium, GTX1650/M1 equivalente) da validare; nessun freeze >250ms ricorrente. Limite demo 500 MB indicativo, RAM processo 2–4 GB, sistema 8 GB; riportare deviazioni senza inventare equivalenze.
## Manuale produttore — una sola sessione
Avvia eseguibile nativo, scegli lingua e grafica, segui obiettivo; verifica movimento/camera e controllo mezzo, segnali del verme, fuga e cavalcata controllabile, salva/riapri; verifica nave e titolo. Feedback: divertimento guida/cavalcata, senso di scala e atmosfera, leggibilità/bug/lag. Su Mac può essere necessario autorizzare app non firmata solo dopo verifica origine da repo e integrità; evitare bypass generalizzati. Test firma e notarizzazione separato.
## Gate
Nessun crash, softlock o perdita salvataggio nota nel percorso; nessuna risorsa non autorizzata. Ogni risultato segnato PASS/FAIL/NOT RUN con evidenza. Se Windows/Mac o doppiaggio non completati, consegnare ciò che è verificato e le lacune; non dichiarare gate pienamente passato. Producer decide se iterare o avanzare.
