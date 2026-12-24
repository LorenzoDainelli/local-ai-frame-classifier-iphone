# LocBox per iPhone

- `LocBoxKit/`: il cuore, senza schermate. Apre il pacchetto fatto dal computer
  (stessa password del forziere), decifra i file a blocchi e legge `dati.db`.
- `LocBox/`: l'app SwiftUI (sblocco, galleria, ricerca).
- `strumenti/fai_vettori.py`: rifà i file finti delle prove con il codice del
  computer. `prove/test_vettori_iphone.py` controlla che restino giusti.

Le prove Swift si fanno su un Mac con `swift test` dentro `LocBoxKit/`.

## Deposito pubblico e costruzione

Questa cartella è pronta per diventare il deposito pubblico dell'app LocBox:
si copia così com'è nella radice del deposito nuovo. Il flusso
`.github/workflows/costruisci.yml` gira su un Mac di GitHub (gratis sui
depositi pubblici), fa le prove di LocBoxKit, costruisce `LocBox.ipa` senza
firma e lo mette nel rilascio «ultima» insieme a `sorgente.json`, la
sorgente per AltStore. Si installa con AltStore (AltServer sul fisso o sul portatile, regola
589): aggiunta la sorgente, le versioni nuove arrivano con un tocco.

## Face ID

La prima volta si scrive la password del forziere; poi l'app la tiene nel
Portachiavi dell'iPhone, aperta solo da Face ID. Si richiede scritta dopo
sette giorni, dopo un riavvio dell'iPhone e dopo cinque Face ID falliti
(regola 594). Il database del pacchetto si apre solo in memoria (regola 387).
Appena si esce dall'app, si richiude (regola 596).
