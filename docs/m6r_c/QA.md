# M6R-B2 e C — capitolo I integrato: verifica
23 dicembre 2026, Godot 4.8, Windows 11 Pro, Core Ultra 7 255U con grafica integrata, 15,5 GB di RAM. Prove senza finestra a 60 passi/s con i soli comandi del giocatore, più revisione visiva dei filmati. **Nessuna persona ha ancora giocato il capitolo.**

[Video di 111 s](capitolo1.mp4) girato nel motore con comandi simulati. Voci di prova: [italiano](voci_it.mp3), [inglese](voci_en.mp3) (Narem, Tessa, Iram).

## Capitolo (`tools\m6r\qa.ps1`)
| Prova | Cosa verifica | Esito |
|---|---|---|
| `ch_a` | da Tessa al segnalatore smontato, in mezzo | superata |
| `ch_foot` | la strada lunga verso il sito, a piedi | superata |
| `ch_b` | fuga nella tempesta, Iram, lezione del passo | superata |
| `ch_quiet` | la stessa fuga a piedi, in silenzio | superata |
| `ch_c` | richiamo, passaggio mancato, presa, tre porte, discesa, nave | superata |
| `ch_well` | attività facoltativa della cisterna, non ripetibile | superata |
| `ch_save` | salvataggio e ripresa di ogni passo, file rovinato, ritorno al riparo | superata |
| `ch_skip` | cinematiche saltate, testi completi nelle due lingue | superata |
| `snd` | voci, passi, motore, rombo, gola, tempesta, musica | superata |

Rieseguite anche le prove di B0 e B1 (gait, rover, edge, run10, eco_*, ride, fauna, npc) e la suite M6R-A: 22 su 22 superate sul codice definitivo. Sull'eseguibile esportato sono stati verificati l'avvio e la prova `ch_c`, che va dal richiamo del verme alla nave.

## Prestazioni
Eseguibile esportato, 1920×1080, un run da 10 s per scena, p95 in millisecondi:

| Scena | Media | Bassa |
|---|---|---|
| A piedi | 16,7 | 8,9 |
| Guida | 15,2 | 13,8 |
| Verme | 14,6 | 10,4 |
| Tempesta | **23,9** | **22,3** |

Memoria di picco circa 1.250–1.275 MB, video 457 MB (media) e 356 MB (bassa). Build 338 MB. La tempesta a 1080p non raggiunge i 60 fps su questa scheda. GTX 1650 e M1 non erano disponibili.

## Difetti trovati e corretti
- Dopo un ritorno al riparo da fermi le gambe restavano ripiegate, con i piedi a 0,95 m da terra: il blocco del piede puntava ancora al luogo precedente. Ora una prova controlla la caviglia dopo ogni ripresa.
- Le sferze potevano colpire fino a 19 m di distanza dopo l'avviso: ora non oltre 9.
- In tempesta il mezzo era sempre più veloce del verme: ora la sabbia lo rallenta.
- Il punto d'uso di alcuni oggetti era a quota zero invece che sul terreno.
- Sul preset basso la polvere non si riduceva: p95 in tempesta da 32,1 a 22,3 ms.

## Audio e voci
- Registrazioni CC0 lavorate e musica originale; fonti in [SOURCES.md](../../assets/m6r/SOURCES.md).
- Voci sintetiche locali (Kokoro-82M), un timbro per personaggio. Riconoscimento automatico: 96,0% delle parole in italiano, 98,7% in inglese. Misura la comprensibilità, non l'espressività.
- Suoni e mix sono stati controllati con misure e spettrogrammi, **non a orecchio**: servono le orecchie del produttore.

## Limiti noti
- **Durata:** il pilota automatico, senza soste, impiega circa 5 minuti. Tutte le battute insieme durano 4 minuti. L'obiettivo di 15–25 minuti non è verificato e potrebbe non essere raggiunto da chi va dritto.
- La recitazione è sintetica. La musica è sintetizzata per modello fisico, non suonata.
- Volti coperti e nessun labiale.
- La nave è una sagoma nella foschia: non è pensata per una vista ravvicinata.
- Il volo basso facoltativo di B1 non è stato realizzato.
- La build macOS è stata esportata ma mai avviata.
- Alla chiusura di alcune prove Godot segnala risorse ancora in uso; nessun effetto osservato in gioco.
