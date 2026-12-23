# B0: animazioni, fisica, camera

[Video prima e dopo](prima_dopo.mp4), stessi comandi simulati.

## Cosa è cambiato
- **Movimento:** le andature procedurali sono sostituite da riprese reali (CMU), scelte in base a velocità, direzione e appoggi. Partenze, arresti e svolte vengono dalle riprese.
- **Piedi:** restano fermi dove toccano, seguono la pendenza e il bacino si adatta.
- **Mezzo:** avvicinamento a piedi, presa del montante, soglia, sedile, mani sul volante. La discesa è il percorso inverso. Nessun teletrasporto.
- **Stato unico del giocatore**, con annullamento e tempo limite. Se entrambi i lati sono ostruiti si resta a bordo con un avviso.
- **Verme:** sagome solide lungo la schiena; chi viene urtato è spinto dalla fisica.
- **Camera:** collisione anche con mezzo e verme, rientro morbido.

## Misure
Prove automatiche senza finestra, `tools\m6r\qa.ps1` con `--qa=gait|rover|edge|run10`.

| Prova | Obiettivo | Risultato |
|---|---|---|
| Deriva del piede, cammino | < 5 cm | 2,1 cm a 60 fps, 1,8 a 30 |
| Deriva del piede, corsa | < 5 cm | 2,4 cm a 60 fps, 3,1 a 30 |
| Deriva, andatura irregolare | < 5 cm | 0,6 cm a 60 fps, 0,8 a 30 |
| Deriva su pendio di 31 gradi | misurata a parte | 1,2 cm |
| Mani sul volante | < 3 cm | 1,0 cm |
| Bacino sul sedile | < 3 cm | 0,0 cm |
| Cicli sali, guida, scendi | 20 | 20 completi, cinque terreni, due lati |
| Corsa casuale con salti | 10 min | simulati a passo fisso: nessuna caduta, blocco, teletrasporto o camera nei solidi |
| Muro, due lati ostruiti, annullamento, mezzo in moto, verme da tre posizioni | | superati |

La prova di slittamento M6R-A contava come appoggio anche la fase di volo della corsa. Ora considera solo il piede a terra: 19%, soglia 30%.

## Anomalie residue
- Nella salita la falda della veste può essere sfiorata dal ginocchio per pochi fotogrammi.
- Le compenetrazioni fra stoffe e telaio sono state controllate a occhio sui fotogrammi, non misurate.
- I dieci minuti di corsa sono simulati, non giocati da una persona.