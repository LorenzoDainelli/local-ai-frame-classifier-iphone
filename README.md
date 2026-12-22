# Visore per iPhone

Il Visore mostra sull'iPhone l'archivio di
[Local AI Frame Classifier](https://github.com/LorenzoDainelli/local-ai-frame-classifier-rilasci),
il programma per Windows che ordina foto e video. Funziona senza connessione:
le foto arrivano dal computer col cavo e restano cifrate sul telefono.

Da solo non serve a niente: ci vuole un pacchetto fatto dal programma.

## Cosa fa

- **Griglia per giorni**, dal più recente. Col pizzico si passa da 1 a 3, 5, 15
  o 31 foto per riga.
- **Foto, video e Live Photo** a piena qualità, anche in HDR.
- **Nodi e persone**: le categorie e i nomi che hai dato sul computer.
- **Cerca** per periodo, luogo, persona, nodo, oggetto e tipo, anche insieme.
- **Preferiti e raccolte**: li fai sul telefono e tornano al computer col cavo.

Non cancella e non modifica le foto, e non fa girare nessun modello.

## Come si installa

Serve un iPhone con iOS 18 o più recente, un computer con
[AltStore](https://altstore.io) e un ID Apple gratuito.

1. Installa AltStore sull'iPhone, seguendo la sua guida.
2. In AltStore apri **Sorgenti**, premi **+** e incolla questo indirizzo:

   ```
   https://github.com/LorenzoDainelli/local-ai-frame-classifier-iphone/releases/download/ultima/sorgente.json
   ```

3. Installa **Visore** dalla sorgente. Le versioni nuove arrivano da lì, con un
   tocco.

La firma gratuita dura sette giorni: AltStore la rinnova, e rinnovarla non
tocca le foto. **Cancellare l'app, invece, porta via il pacchetto**, che va
ricopiato dal computer.

## Come arrivano le foto

Sul computer serve anche l'app **Dispositivi Apple** (o iTunes). Collega l'iPhone
col cavo e, nel programma sul computer, apri **Dispositivi**.
Lì scegli cosa portare e fai partire la copia. Le volte dopo passa solo quello
che è cambiato. Mentre arriva, il Visore lo dice e aspetta.

## Privacy

- Il pacchetto è cifrato file per file, con la password scelta sul computer.
- Si apre con la password o con Face ID. La password si richiede ogni sette
  giorni, dopo un riavvio e dopo cinque Face ID falliti.
- Appena esci dall'app si chiude. Se lo schermo viene registrato, si copre.
- Non usa internet e non manda niente a nessuno.
- Chiede la posizione solo per un diario di quando e dove apri l'archivio. Il
  diario resta cifrato sul telefono e torna solo al tuo computer, col cavo. Il
  permesso si può rifiutare.
- **Se perdi la password, nessuno può aprire il pacchetto.** Le foto originali
  restano sul computer.

## Per chi guarda il codice

| Cartella | Cosa c'è |
|---|---|
| `VisoreKit/` | il cuore, senza schermate: apre il pacchetto, decifra i file, legge i dati |
| `Visore/` | l'app in SwiftUI |
| `VisoreProve/` | le prove delle schermate |
| `strumenti/` | gli strumenti per le prove e per la sorgente di AltStore |

Le prove del cuore girano su un Mac con `swift test` dentro `VisoreKit/`.
`.github/workflows/costruisci.yml` fa le prove e costruisce `Visore.ipa` su un
Mac di GitHub.
