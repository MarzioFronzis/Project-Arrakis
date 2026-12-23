# Roadmap — prima demo
Stato corrente: M0–M5 tecnicamente implementate, M6 respinta dal produttore. Revisione obbligatoria [M6R](M6R_CREATIVE_REWORK.md): M6R-A prova artistica: stile approvato, animazioni/collisioni respinte. Nuovo [mandato capitolo](M6R_BC_GAMEPLAY_CHAPTER.md): B0 animazioni/collisioni bloccante; B1 ecologia, mob e cavalcata; B2 quest e capitolo I; C audio/cinematiche, poi nuovo gate M6. Nessuno sviluppo M7 prima di approvazione. Claude aggiorna docs/STATUS.md con stato reale, evidenze, commit e blocchi. Sequenza obbligatoria; iterare sui gate prima di espandere.
| Gate | Contenuto | Uscita |
|---|---|---|
| M0 setup | rileva Godot, struttura, input, automazioni, ambienti | import pulito, smoke headless, comando utente semplice |
| M1 camminare | camera 3a persona, terreno seed/chunk, rocce, spawn, acqua/HUD | 10 min senza cadute/softlock, seam e righe test; prototipo nativo |
| M2 guida | veicolo arcade, transizioni, reset, controller | viaggio fra POI e reset sicuro, streaming veloce |
| M3 minaccia | creature autonome, segnali, zone rocciose, tempesta | scenario ripetibile: attrazione, minaccia, fuga, checkpoint |
| M4 cavalcata | richiamo, aggancio, controllo libero, stabilità, discesa, camera | 3 percorsi, rotte opposte controllabili, fallimento e ripristino |
| M5 storia | rifugio/3 obiettivi, dialoghi IT/EN TTS, cinematiche in-engine, salvataggi, nave originale | sequenza completa replay e continue; trailer non sostitutivo del gameplay |
| M6 demo | pass artistico/audio, UI, impostazioni/controller, benchmark, export Windows/Mac | 15–25 min target, regression suite, build e report QA; gate produttore |
## Dopo M6 (non approvato per sviluppo ora)
M7: regioni e posizioni persistenti, capitolo II e primo contatto. M8: estrazione e commercio leggero, fasi mondo, cavalcata libera. M9: avamposti e progressione narrativa, combattimento minimo opzionale. M10: conclusione campagna, rifinitura, hardware QA e valutazione diritti. Nessuna espansione se demo non convince.
## Metodo
Prima vertical slice su regione piccola, poi estendere; ridurre il raggio visivo e densità se necessario senza sacrificare leggibilità. Interventi del produttore: setup/accessi iniziali, test M6, decisioni narrative sostanziali. Non saltare milestone per aggiungere richieste future; proporre backlog. Misure e tempi sono obiettivi, non promesse.
