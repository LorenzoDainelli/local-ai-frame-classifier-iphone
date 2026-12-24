# Lo stile dell'app LocBox

Approvato dall'utente il 21 novembre 2026 (bozza A, versione 3.0.24): «semplicemente
impeccabile». Ogni cambio futuro all'app LocBox segue questa linea. Se qualcosa qui non basta,
si fa una bozza, la si mostra all'utente e si aspetta che scelga.

## L'idea

- È lo stesso programma del fisso e del portatile, adattato al telefono: stessi colori,
  stesso carattere con le grazie, stessi tempi delle animazioni.
- Le foto sono il centro. Tutto il resto è sobrio, caldo e leggero. Niente fronzoli.
- Il tema segue l'iPhone (chiaro o scuro). L'app LocBox si usa in verticale e in orizzontale.
- La foto aperta si comporta esattamente come l'app Foto di iPhone. È la cosa più importante.

## I mattoni (tutti in `LocBox/Stile.swift`)

Si usano sempre questi. Non si scrivono colori, caratteri o tempi a mano nelle schermate.

- **Colori `Tinta`**: gli stessi di `officina/web/statici/css/fondamenta.css`, chiaro e
  scuro. Accento arancio terracotta. `alone` (accento leggero) fa da sfondo alle icone.
  Sopra le foto si usano i colori fissi (`carta`, `arancio`) e il vetro scuro.
- **Carattere `Carattere`**: Source Serif 4 (licenza OFL, in `LocBox/Caratteri`) per i
  titoli, le date e i nomi grandi. Il testo di sistema serve per le scritte piccole e i comandi.
- **Movimento `Moto`**: `gesto` 180 ms, `passo` 260 ms, `scena` 360 ms, sempre con la curva
  (.2,.8,.2,1). `molla` serve per i rimbalzi piccoli e `foglio` per i fogli dal basso.
- **Vetro liquido** (`.vetro`, `GruppoDiVetro`, `Vetro`): acceso di base, come su iPhone, si
  spegne in Impostazioni › Aspetto con l'interruttore. Si usa solo per i comandi che
  galleggiano: tasti tondi, vetrini sopra le foto, barra in basso, barra della scelta,
  annunci, pillole, testa compatta (sfumata). È lo stesso vetro della barra di iPhone
  (`regular`), uguale in tutta l'app; dentro il vetro scritte e simboli usano i colori di
  sistema (`.primary`), così si leggono sopra le foto chiare e scure. Anche sopra una foto o
  un video aperti e in A caso è lo stesso vetro, mai un vetro chiaro né scuro forzato. Nella foto aperta anche data e ora stanno in una pillola di vetro. Mai sul contenuto (righe, carte,
  pillole dei filtri). Spento, o con «Riduci trasparenza», o prima di iOS 26: tornano i pezzi
  pieni di prima. Il tasto A caso diventa vetro arancio. Tutto il vetro è **vivo** come il
  pallino delle barre di iOS 26: al tocco si gonfia, fa da lente e rimbalza.
- **Pezzi**:
  - `Testa`: il titolo grande serif, con «Indietro» sopra quando serve e i tasti tondi a destra.
  - `TestaCompatta`: la barra sottile che compare scorrendo.
  - `Tondo`: il tasto tondo 38 pt. Dentro un menu si usa `FacciaTondo`.
  - `Vetrino`: il tasto di vetro 44 pt sopra le foto. Dentro un menu si usa `FacciaVetrino`.
  - `Pillola`: per gli anni, i filtri e le scelte. Chi ha la × si toglie.
  - `Scheda` + `Riga` + `Separa`: le liste a carta. `Riga` ha l'icona, il nome su 2 righe
    al massimo, il sottotitolo, il numero e la freccia.
  - `Fila`: le pillole che vanno a capo. Una pillola troppo lunga si accorcia e non esce mai
    dal bordo.
  - `Annunci`/`AvvisoPillola`: il messaggino a pillola che sale dal basso e sparisce da solo
    dopo circa 2 s («Nei preferiti», «Aggiunte a …»).
  - `Vuoto`: la pagina vuota gentile, con icona, titolo serif e una riga di spiegazione.
  - `.foglioStile()`: i fogli dal basso, con angoli 26 e maniglia. Col vetro acceso sono di
    vetro liquido come i fogli di iOS 26 (a tutta altezza diventano pieni da soli); col vetro
    spento tornano pieni color carta.
  - I tasti di vetro vicini stanno in un `GruppoDiVetro` (la testa delle griglie, la fila in
    alto della foto aperta, i tondi in cima): il vetro si fonde e si trasforma tra un tasto e
    l'altro, e quando compaiono o spariscono il vetro si forma e si scioglie come su iPhone.
  - `.senzaBarraDiSistema()`: tutte le pagine usano la nostra testa, non la barra di iOS.
    Il dito da sinistra per tornare indietro resta attivo.

## Le schermate

- **Blocco**: il lucchetto, «LocBox» grande in serif e la scadenza della firma. Il campo
  password è centrato e prende il bordo arancio quando è attivo. Il tasto Apri si riempie
  mentre controlla. Se la password è sbagliata o corta, il campo trema. In orizzontale le
  due metà stanno affiancate.
  Finché non arriva il primo pacchetto vero, l'app LocBox ricorda la prova con le foto finte e
  la apre con Face ID. Con il primo pacchetto vero la prova sparisce.
- **Barra in basso**: la barra vera di iPhone (iOS 26, vetro liquido di sistema), bassa come
  in Foto, con solo **Scatti, Nodi, Persone**; la sezione scelta è arancio. Toccare di nuovo
  la sezione in cui sei riporta alla prima pagina o in cima. Durante «Scegli» la barra sparisce e la barra della scelta prende esattamente il suo posto (stessa cima), così le foto non si muovono.
- **Scatti e foto**: «Scatti» è il nome della galleria (sezione, titolo, giro). «Foto» resta
  dove si parla di una foto o del tipo foto (contro Live e video).
- **In alto a destra**, in ogni pagina principale: la **lente (Cerca)** a sinistra
  dell'**ingranaggio (Impostazioni)**, e subito a destra il tasto **A caso**: tondo arancio
  pieno di 44 pt con le due frecce che si incrociano, 2 pt più staccato degli altri. È
  l'unico tasto colorato della testata. Il primo giorno ha un anello che pulsa piano.
- **A caso** (bozza A scelta): il tasto apre un foglio con il tipo di scatto (Foto, Live,
  Video: si accendono anche insieme, almeno uno resta acceso), i nodi (un livello alla volta,
  come in Impostazioni di iPhone: la riga sceglie il nodo, la freccia a destra entra nei figli;
  in cima la strada fatta, che si tocca per tornare, e il nodo in cui sei in serif, poi «Tutto
  questo nodo»; il nome va su due righe e «N scelti dentro» in arancio dice dove ci sono scelte), le persone, gli anni,
  tre interruttori (prima i preferiti, audio dei video, ricomincia alla fine) e il ritmo
  (3, 5 o 8 secondi). In fondo il numero di scatti corre verso quello nuovo e il tasto
  «Mescola e guarda» parte. La mostra è nera, a tutto schermo, come le storie: barre in
  alto a gruppi di dieci (si riempiono solo col tempo, senza animazioni: quella finita resta
  piena e non riparte mai da capo), tocco a destra avanti, a sinistra indietro, al centro nasconde i
  comandi, tenere premuto ferma, due tocchi mettono il cuore, giù chiude. Le foto si muovono
  piano, i video e le Live partono da soli, l'audio sale piano. Un video parte solo quando
  è pronto e caricato (niente scatti all'inizio), anche l'ultimo della fila.
  Accanto a Chiudi c'è «Mostra nella galleria»: chiude la mostra e porta in Scatti con
  quella foto o quel video al centro.
- **Scatti**, come l'app Foto di iPhone: lo scatto più nuovo è in basso a destra, quello prima
  alla sua sinistra, e così via; i più vecchi stanno sopra. La griglia si apre dal fondo, con
  gli ultimi scatti in vista, e salendo si torna indietro nel tempo. Non ci sono più
  intestazioni di giorni, mesi o anni: le foto stanno tutte attaccate, in una griglia sola.
  In cima restano fermi il titolo serif «Scatti», sotto la data di quello che si vede e a destra
  i tasti (tondo col cuore per le Raccolte, lente, ingranaggio, A caso); le foto scorrono sotto. Niente barra sfocata: solo una
  **sfumatura scura** (`SfumaturaScura`, nero dal 62% a niente) che sparisce verso il basso
  e anche verso destra, così sta sotto le scritte ma non sotto i tasti di vetro, che restano
  uguali alla barra in basso (con il titolo in mezzo la sfumatura sta al centro),
  con titolo e data **bianchi** e un'ombra leggera, perché si leggano sopra ogni foto. La
  stessa sfumatura e le stesse scritte bianche stanno nella testa compatta di tutte le
  altre pagine (persona, nodo, raccolte), così tutte le teste sono uguali. La data segue lo schermo e cambia con le cifre che
  scivolano: un giorno «12 Nov 2026», lo stesso mese «8–12 Nov 2026», due mesi
  «28 Ott – 3 Nov 2026», due anni «28 Dic 2025 – 3 Gen 2026»; a 15 per riga i mesi
  («Ott–Nov 2026»), a 31 gli anni («2025–2026»). Sotto la data non c'è altro: niente
  conteggio e niente fila di pillole. L'ultima riga di foto finisce appena sopra la barra in
  basso (si usa l'altezza vera della barra, contata una volta sola: niente riga vuota sotto), mai sotto. Si pizzica come in Foto di iPhone: 1, 3, 5 (di base),
  15 o 31 foto per riga. Mentre pizzichi non si ingrandisce mai la pagina: ogni foto si sposta
  e cambia misura un poco alla volta fra il suo posto di prima e quello del livello nuovo,
  seguendo le dita. La griglia non scorre e non trema; la foto sotto le dita resta sotto le
  dita, al passo di livello c'è una piccola vibrazione e, lasciate le dita, una molla finisce
  o annulla il passo. Ai bordi (1 e 31) l'elastico è duro. Le miniature diventano più nitide
  quando si ingrandiscono; a 1 per riga si vede la foto vera. In orizzontale le colonne
  aumentano (3, 7, 9, 25, 51). Le miniature compaiono sfumando, e tenendo premuto se ne vede
  l'anteprima. A destra c'è la barra per correre fra gli anni: in alto i più vecchi, in basso
  i più nuovi. Il modo di prima (dal più nuovo in alto, con le intestazioni dei giorni) resta
  nel codice: si riaccende con `Griglia.comeIPhone = false` in `LocBox/GrigliaNativa.swift`.
  Le altre griglie (nodi, persone, raccolte, ricerca) restano come prima.
- **Foto aperta**, come l'app Foto di iPhone:
  - in alto: il vetrino Indietro, la data e l'ora in serif, il vetrino Informazioni;
  - in basso: la **striscia delle miniature** di prima e dopo, con quella attuale più larga,
    al centro. Toccarne una porta lì;
  - sotto la striscia: il cuore, «Mostra nella galleria», togli dalla raccolta, aggiungi a
    una raccolta. «Mostra nella galleria» (come «Mostra in Tutte le foto» dell'iPhone) c'è
    ovunque tranne quando la foto è aperta da Scatti: chiude tutto, va in Scatti e mette
    quella foto al centro della griglia;
  - **un tocco** nasconde o rimostra tutto. Da nascosto lo sfondo diventa nero;
  - **tenendo premuto** la live photo si muove finché tieni. Compare la scritta LIVE, che
    diventa arancio mentre si muove;
  - due tocchi mettono il cuore grande, che compare con una molla e sparisce da solo dopo
    meno di un secondo (anche in A caso);
  - giù di scatto chiude, su apre le informazioni;
  - si apre e si chiude con lo zoom dalla miniatura.
  - **video**: una sola riga di vetro, play/pausa a sinistra, la barra al centro, audio a
    destra. Il tempo non si vede. La barra è sottile, senza pallino, e scorre liscia (segue
    ogni fotogramma). Toccandola diventa un po' più spessa, i due tasti spariscono e sopra
    compaiono a sinistra il tempo passato «00:03,45» e a destra quello che manca «00:05»
    (arrotondato in su, senza meno). Il dito sposta in modo relativo, l'immagine segue il dito.
    Il video compare con una dissolvenza solo quando il primo fotogramma è pronto: prima si
    vede la miniatura, mai fotogrammi a metà. Il video parte solo quando ha abbastanza dati
    per andare liscio, e se i dati finiscono aspetta e riparte da solo: mai fermo per sempre.
    Mentre un video va, le foto vicine si preparano piano, per non rubargli forza.
  - **suono**: i video aperti e le live tenute premute suonano sempre, anche con l'iPhone
    in silenzioso. Se togli l'audio con l'altoparlante, restano muti anche i video dopo,
    finché non esci dall'app LocBox. Quello che parte muto da solo non ferma la musica che stai
    ascoltando. Togliere o mettere il suono non ferma e non fa scattare mai il video. Quando chiudi la foto il suono smette subito.
    Un video parte solo a animazione di apertura finita e con la pagina ferma su di lui:
    mai una partenza che poi ricomincia da capo.
  - le foto si aprono alla misura dello schermo (con l'HDR) e passano dalla miniatura alla
    foto vera con una dissolvenza breve, già pronta per lo schermo; le foto vicine si
    preparano solo quando la fila si è fermata, mai mentre scorre; la foto intera, con tutti i suoi pixel, arriva
    appena la ingrandisci con due dita. Mentre sei nella foto aperta la griglia sotto non si
    muove: si mette sulla foto giusta solo quando chiudi.
    All'apertura si vede subito la foto toccata, ferma, finché la fila delle pagine non è
    davvero su di lei: mai un lampo di un'altra foto. Le miniature, appena cambiano scatto,
    si svuotano prima di caricare quella nuova.
- **Informazioni**: un foglio a metà schermo. In cima giorno, ora e luogo, poi le carte e le
  pillole di persone e nodi, che vanno a capo.
- **Nodi** (bozza A scelta il 22 novembre 2026, con le righe della bozza B): righe a carta,
  non riquadri, con il **mosaico di 4 foto** (64 pt) che al tocco si apre e si inclina un poco.
  Sotto il nome: quante sottocategorie e il periodo. Il nome **non deve mai sovrapporsi né
  uscire dalla carta**: sta su 2 righe al massimo, il numero non si stringe e il nome ha la
  precedenza. Le righe entrano a cascata.
- **Dentro un nodo**: in cima tre foto grandi e nitide (le foto prese dall'originale alla
  misura giusta, mai una miniatura piccola allargata), poi la carta dei numeri (scatti nel ramo, solo
  qui, periodo). Le sottocategorie a righe: le prime 4, poi «Mostra tutte». Poi «Negli anni»
  a barre che crescono, «Dove» a pillole e le persone in fila. Toccare un anno o un luogo
  lascia nella griglia solo quelle foto e compare la pillola con la × per toglierlo.
  «Solo qui», l'ordine delle sottocategorie e quello delle foto stanno nel menu «…».
  In alto a destra, prima del «…», il **cuore** in un tondo di vetro: acceso è arancio.
  I nodi col cuore compaiono in cima alla pagina Nodi sotto «Col cuore», nell'ordine in cui
  sono stati messi, poi «Tutti». Il cuore dei nodi resta sull'iPhone, uno per archivio.
  Il tasto «Indietro» toglie un passo dalla strada della sua sezione. Nelle griglie (nodi,
  persone, raccolte) è un tondo di vetro con la freccia, fermo in alto a sinistra sopra la
  griglia, e non scorre con le foto: così si preme sempre, anche nei nodi più grandi e dopo
  aver scorso. La testa gli lascia il posto. Il cuore del nodo si preme in un'area più
  grande del tondo. I tasti nella testa delle griglie (cuore, Scegli, tre puntini) rispondono
  al primo tocco leggero, subito, senza il piccolo ritardo dello scorrere, e come i tasti di
  iPhone valgono anche se il dito scivola un poco: partito da un tasto, il dito non fa
  scorrere la pagina. Ogni tasto si prende in almeno 44 punti, anche se disegnato più piccolo.
- **Persone**: in cima «Le più presenti», quattro volti con l'anello arancio che si riempie
  secondo quante foto hanno. Poi tutte dalla A alla Z, divise per lettera, con l'indice delle
  lettere a destra da toccare o strisciare. Al tocco il volto prende l'anello arancio.
- **Dentro una persona**: il volto grande che entra con una molla e fa un battito arancio,
  la carta dei numeri (la prima foto, l'anno con più, l'ultima), «Spesso insieme a» con i
  volti, «Negli anni», «Dove», «Nei nodi» e «Insieme, in due» con i volti sovrapposti.
  Anni e luoghi filtrano la griglia come nei nodi.
- **Cerca**: si apre a tutto schermo. In alto la ricerca a pillola, poi il tasto filtri e
  «Chiudi». Sotto ci sono le pillole dei filtri attivi con la ×, le ricerche recenti in una
  carta, gli anni e i filtri come pillole che vanno a capo. I risultati hanno prima le righe
  trovate (persone, nodi, luoghi, anni), poi la griglia.
- **Raccolte**: «Preferiti» in una carta a parte, poi le tue raccolte. Tenendo premuto si
  rinomina o si elimina.
- **Impostazioni**: foglio con la stessa grafica di «A caso»: titolo con riga sotto e tondo
  con la X, in cima due tessere (Vetro liquido, Proporzioni vere), poi le carte a gruppi
  (Firma, Blocco, Riservatezza, Foto aperta, A caso, Pacchetto, Licenze) che entrano una dopo
  l'altra, e in basso una barra di vetro col numero di scatti e «Rivedi il giro di benvenuto».
- **Giro di benvenuto**: l'icona in un quadrato arancio leggero, il titolo serif, i puntini
  che si allungano e il tasto pieno arancio.

## Regole fisse

- I testi sono in italiano semplice e corto. I nomi dei comandi nel giro e nelle impostazioni
  devono corrispondere ai gesti veri.
- Animazioni sempre: le cose compaiono sfumando o scivolando, mai di colpo. I tocchi
  importanti hanno la vibrazione leggera.
- Le pagine lasciano spazio sotto (circa 100 pt) per la barra che galleggia.
- Niente prove a misura di telefono per il programma del PC. L'app LocBox invece è per il
  telefono, verticale e orizzontale.
- Il compilatore è GitHub (macos-26 con Xcode 26). L'app parte da iOS 18: le funzioni di
  iOS 26 (il vetro) si usano solo con il ripiego per le versioni prima.
- La pillola e i tasti della testa non si schiacciano mai: è il titolo che si accorcia.
- La logica non si tocca per cambiare la grafica: sicurezza, scudo, diario, cassetto e
  pacchetto restano come sono.
