# Cthulhu

Gioco di ruolo con Custode digitale: il giocatore interpreta gli investigatori,
il programma fa da Master. Client in Godot 4.7, pensato per GitHub Pages e iPad.

## Come e' diviso il progetto

- **Questo repository (client)**: regole, schede, mappa e interfaccia.
  Non contiene mai il testo dei moduli di avventura.
- **GURPS-custode (privato)**: servizio sul Mac con compilatore dei moduli,
  Custode IA e avventure convertite.
- **Firebase**: collega client e Custode, tiene stanze e registro di campagna.

## Stato

1. [x] Motore delle regole a d100 con prove automatiche
2. [ ] Il Faro Senza Luce in solitaria, due investigatori, a pulsanti
   - [x] Motore dell'avventura: luoghi, azioni, indizi, orologi, eventi, finali
   - [x] Conversione del Faro (nel repository privato)
   - [x] Scontri collegati all'avventura: la partita arriva ai finali
   - [x] Interfaccia per iPad (da provare su un iPad vero)
3. [ ] Custode IA sul Mac per il testo libero
4. [ ] Firebase e stanze con piu' giocatori
   - [x] Stanze con codice: il Custode le apre dal gioco caricando i file, gli altri entrano, la partita si salva online
   - [ ] Piu' giocatori nella stessa stanza, ognuno con i propri investigatori
5. [ ] Secondo scenario e registro di campagna

## Versione web

A ogni caricamento su `main` il gioco viene esportato e messo sul ramo
`gh-pages`. La versione pubblica contiene solo l'avventura di prova.

## Stanze online

`rete/rete.gd` parla con Firebase via REST: accesso anonimo, ingresso con il
codice della stanza, avventura e mappe ricevute dal Custode, partita salvata
nella stanza. Gli identificativi del progetto Firebase vanno in
`rete/firebase.json`; sono pubblici per natura, la protezione la fanno le
regole del database (nel repository privato).

## Giocare sul proprio computer

1. Dal repository privato GURPS-custode:
   `python3 strumenti/installa.py /percorso/IlFaroSenzaLuce.pdf /percorso/GURPS`
   Copia l'avventura e ritaglia le mappe in `avventure_private/`, che Git ignora.
2. Apri il progetto con Godot 4.7 e premi Avvia.

Senza avventure private resta giocabile solo la piccola avventura di prova.

Per controllare l'impaginazione a una data risoluzione:

```
godot --path . --resolution 1024x768 -- --schermate=/cartella/delle/immagini
```

## Motore delle regole

In `regole/`, senza interfaccia, guidato da `ambientazioni/cthulhu_7e.json`:

- `dadi.gd`: d100 con dadi bonus e penalita', formule di danno
- `prove.gd`: gradi di successo, tiro forzato, spesa di Fortuna, tiri contrastati
- `investigatore.gd`: scheda, valori derivati, salvataggio
- `sanita.gd`: tiro Sanita', trauma, follia temporanea e indefinita
- `combattimento.gd`: ordine di DES, mischia, manovre, armi da fuoco, ferite

Le regole seguono le Regole Introduttive della 7a edizione, piu' la spesa
di Fortuna prevista dal Faro.

## Motore dell'avventura

`avventura/partita.gd` fa girare un'avventura descritta in JSON: movimento tra
luoghi, azioni con prova e gradi cumulativi, indizi, orologi degli antagonisti,
eventi, finali, tiro forzato e Fortuna in sospeso, salvataggio. Il formato e'
mostrato da `prove/dati/avventura_di_prova.json`, un'avventura originale.

Alla fine dell'avventura viene la fase di sviluppo (`regole/sviluppo.gd`):
prove d'esperienza sulle abilita' spuntate, 2D6 Sanita' a chi arriva al 90%,
recupero della Fortuna, ricompense di Sanita' del modulo (`"ricompense"`), tempo
libero che guarisce le ferite (salvo `"tempo_libero": false`, per i capitoli di
campagna) e auto-sostegno con i trascorsi e la connessione chiave. Gli
investigatori creati dal giocatore tornano nello schedario cambiati
(`avventura/schedario.gd`), che si allinea con l'archivio online del giocatore
(`avventura/archivio.gd`): stessi investigatori e stessa partita su iPad e Mac.

Nebbia sulle mappe: ogni mappa puo' avere un elenco `"nebbia"` di zone
(rettangolo `"area": [x0, y0, x1, y1]` o poligono `"punti"`, in frazioni
dell'immagine), con `"modo": "buio"` o `"ritaglio"`. Una zona si scopre quando
qualcuno entra in uno dei suoi `"luoghi"`, quando vale la condizione
`"rivela"` o con l'effetto `{"svela": id}`; `{"copri": id}` la nasconde di
nuovo. Un luogo con `"appare_se"` resta fuori dalla mappa e dalle uscite
finche' la condizione non e' vera. Nell'editor, sezione Mappe e nebbia, le
zone si disegnano trascinando sulla mappa.

Personaggi: la sezione `"png"` di un modulo puo' dare a ogni personaggio
`"nome"`, `"ruolo"`, `"descrizione"`, `"ritratto"` (immagine nello zip) e
`"note"` con condizione ({"se", "testo"}) che si aggiungono quando si
avverano. L'effetto `{"incontra": id}` lo mette nel pannello Personaggi; nelle
campagne i personaggi conosciuti passano al capitolo dopo. Gli investigatori
possono avere una foto (scelta o scattata dalla scheda) o un `"ritratto"` del
modulo.

Calendario: `"inizio": {"data": "1923-01-01"}` da' date e giorni della
settimana; condizioni `giorno`, `giorno_almeno`, `dopo`, `prima`,
`giorno_settimana`; effetto `{"aspetta_fino": [giorno, "hh:mm"]}`; azioni
`"una_al_giorno"`.

Sul browser dell'iPad i campi di testo sono campi HTML veri posati sopra
quelli del gioco (`interfaccia/tastiera_web.gd`), cosi' la tastiera compare
sempre.

`avventura/scontro.gd` gioca gli scontri: ordine di DES, risposta a ogni
attacco, colpi mirati ai punti deboli, spine avvelenate, creature che si
avvinghiano, munizioni, ritirata. Si ferma ogni volta che serve una scelta.

Munizioni: ogni arma da fuoco parte carica, con due ricariche in tasca
(`"ricariche"` sull'arma per cambiarle). Ricaricare costa un round: due colpi, o
il caricatore intero (`"caricatore": true`, e le automatiche). Fuori dagli scontri
si ricarica da soli. Un'arma trovata nell'avventura non ha scorta. La scorta torna
dormendo a casa.

## Prove

Per controllare un'avventura e giocarla a caso molte volte:

```
godot --headless --path . -s strumenti/prova_avventura.gd -- /percorso/avventura.json 400
```

Per le prove del motore:

```
godot --headless --path . --import
godot --headless --path . -s prove/esegui_prove.gd
```
