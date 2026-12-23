# M6R-B1 — ecologia, creature, cavalcata: verifica
23 dicembre 2026, Godot 4.8, Windows 11, Core Ultra 7 255U. Prove senza finestra a 60 passi/s, comandi e camera reali (`tools/m6r/qa.ps1`), più revisione dei filmati.

## Ecologia, fuori da ogni missione
| Condizione | Segnali | Caccia | Colpo | Allarme max | Verme nell'inquadratura |
|---|---|---|---|---|---|
| Guida continua | 15 s | 60 s | 68 s | 1,00 | 17,0 s |
| Corsa a piedi | 21 s | 43 s | 46 s | 0,94 | 8,4 s |
| Cammino ritmico | 60 s | mai in 120 s | mai | 0,70 | 0 s |
| Passo irregolare | mai in 120 s | mai | mai | 0,00 | — |
| Corsa sulla roccia | mai in 120 s | mai | mai | 0,00 | — |

Parametri in `scripts/m6r/ecology.gd`: soglia d'ascolto 0,35, soglia di caccia 0,72, accumulo 0,032/s per unità di rumore.
Il criterio "verme nell'inquadratura" è stato aggiunto dopo che una prima versione passava i test pur restando sempre alle spalle del giocatore (0 s in vista).

## Cavalcata
Tre percorsi completi: richiamo, presa in movimento, guida (svolte di 138–176°), discesa a terra. Presa fuori portata rifiutata, caduta con controllo restituito. Mani e piedi sui punti previsti entro 0,1 cm; spostamento massimo del bacino per fotogramma in salita 0,27 m.

## Fauna e abitanti
Due specie, 28 animali al massimo, distribuiti in otto zone. Scarabeo: pattuglia, fuga, si interra. Sferza: avviso di circa 2,7 s prima del colpo, pausa fra i colpi, abbandona chi si allontana, si ritira in tempesta. Tessa, Mirsa e Dorel compiono tre tappe ciascuno senza toccare muri e si riparano in tempesta.

## Difetti trovati e corretti
- Tutti gli oggetti del nuovo generatore erano rovesciati (facce verso l'interno): corretti e ricotti.
- Un riposizionamento del verme poteva lanciare via il giocatore a migliaia di m/s: il personaggio non eredita più velocità dalle superfici mobili.
- Il tempo della salita avanzava due volte: la rincorsa era saltata.

## Limiti noti
- Il volo basso facoltativo non è stato realizzato.
- La navigazione della fauna è locale, senza mappa di navigazione.
- Le prove sono automatiche: manca il giudizio di una persona al comando.