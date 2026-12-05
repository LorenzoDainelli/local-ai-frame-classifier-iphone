import XCTest

final class GrigliaProve: XCTestCase {
    private var app: XCUIApplication!

    override func setUp() {
        continueAfterFailure = true
        app = XCUIApplication()
        app.launchArguments = ["-visore.prova", "YES", "-visore.giro.visto", "YES", "-visore.livello", "2",
                               "-visore.vetro", "YES", "-visore.scudo.saltato", "YES"]
    }

    private func scatta(_ nome: String) {
        let a = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        a.name = nome
        a.lifetime = .keepAlways
        add(a)
    }

    private func descrivi(_ nome: String) {
        let a = XCTAttachment(string: app.debugDescription)
        a.name = nome
        a.lifetime = .keepAlways
        add(a)
    }

    private func fotoAlCentro(_ griglia: XCUIElement) -> XCUIElement {
        let tutte = griglia.images.matching(NSPredicate(format: "label == 'Foto'"))
        let quadro = griglia.frame
        let centro = CGPoint(x: quadro.midX, y: quadro.minY + quadro.height * 0.55)
        var scelta = tutte.element(boundBy: 0)
        var meglio = CGFloat.greatestFiniteMagnitude
        for n in 0..<min(tutte.count, 60) {
            let una = tutte.element(boundBy: n)
            let f = una.frame
            guard f.width > 4, f.minY > quadro.minY + quadro.height * 0.25, f.maxY < quadro.maxY - 110 else { continue }
            let dx = f.midX - centro.x
            let dy = f.midY - centro.y
            let d = dx * dx + dy * dy
            if d < meglio {
                meglio = d
                scelta = una
            }
        }
        return scelta
    }

    private func periodo() -> XCUIElement {
        app.staticTexts["periodo"].firstMatch
    }

    private func controllaPeriodo(_ nome: String) {
        let data = periodo()
        XCTAssertTrue(data.waitForExistence(timeout: 10), "manca la data sotto il titolo (\(nome))")
        var piena = false
        for _ in 0..<10 where data.exists {
            if !data.label.trimmingCharacters(in: .whitespaces).isEmpty {
                piena = true
                break
            }
            sleep(1)
        }
        XCTAssertTrue(piena, "data vuota (\(nome))")
    }

    private func senzaIntestazioni(_ nome: String) {
        XCTAssertEqual(app.collectionViews.firstMatch.staticTexts.count, 0,
                       "nella griglia ci sono ancora intestazioni (\(nome))")
    }

    private func raccolteVisibili() -> Bool {
        let tasto = app.buttons["raccolte"].firstMatch
        return tasto.exists && tasto.isHittable
    }

    private func senzaPillole() -> Bool {
        !app.buttons["Tutte"].exists && !app.staticTexts["Tutte"].exists
    }

    private func togliAvvisi() {
        let trampolino = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        for nome in ["Don’t Allow", "Don't Allow", "Non consentire"] {
            let tasto = trampolino.buttons[nome]
            if tasto.waitForExistence(timeout: 1) { tasto.tap() }
        }
    }

    private func apri() -> XCUIElement {
        app.launch()
        togliAvvisi()
        let tasto = app.buttons["Apri"]
        XCTAssertTrue(tasto.waitForExistence(timeout: 30))
        scatta("0-sblocco")
        tasto.tap()
        let griglia = app.collectionViews.firstMatch
        XCTAssertTrue(griglia.waitForExistence(timeout: 240))
        sleep(2)
        togliAvvisi()
        return griglia
    }

    func testPizzicoEApertura() {
        let griglia = apri()
        scatta("1-cinque-per-riga")
        controllaPeriodo("cinque")
        senzaIntestazioni("cinque")
        griglia.pinch(withScale: 0.45, velocity: -1.5)
        sleep(1)
        scatta("2-quindici-per-riga")
        controllaPeriodo("quindici")
        griglia.pinch(withScale: 0.45, velocity: -1.5)
        sleep(1)
        scatta("3-trentuno-per-riga")
        controllaPeriodo("trentuno")
        griglia.pinch(withScale: 6, velocity: 3)
        sleep(1)
        scatta("4-ingrandita")
        griglia.pinch(withScale: 3, velocity: 2)
        sleep(1)
        scatta("5-una-per-riga")
        griglia.pinch(withScale: 0.3, velocity: -2)
        sleep(1)
        scatta("6-di-nuovo-piccola")
        senzaIntestazioni("di nuovo piccola")
        let cella = fotoAlCentro(griglia)
        XCTAssertTrue(cella.waitForExistence(timeout: 10))
        cella.tap()
        sleep(2)
        scatta("7-foto-aperta")
        let indietro = app.buttons["Indietro"].firstMatch
        if indietro.waitForExistence(timeout: 15) { indietro.tap() }
        sleep(2)
        scatta("8-foto-chiusa")
        XCTAssertTrue(griglia.exists)
    }

    func testMostraNellaGalleriaPortaInScatti() {
        let radice = apri()
        fotoAlCentro(radice).tap()
        sleep(2)
        XCTAssertFalse(app.buttons["mostra-nella-galleria"].firstMatch.exists,
                       "aperta da Scatti non serve «Mostra nella galleria»")
        app.buttons["Indietro"].firstMatch.tap()
        sleep(2)
        app.buttons["Nodi"].firstMatch.tap()
        sleep(1)
        let nodo = app.buttons.matching(identifier: "nodo").firstMatch
        XCTAssertTrue(nodo.waitForExistence(timeout: 10))
        nodo.tap()
        sleep(2)
        let griglia = app.collectionViews.firstMatch
        XCTAssertTrue(griglia.waitForExistence(timeout: 10))
        fotoAlCentro(griglia).tap()
        sleep(2)
        let mostra = app.buttons["mostra-nella-galleria"].firstMatch
        XCTAssertTrue(mostra.waitForExistence(timeout: 15), "aperta da un nodo manca «Mostra nella galleria»")
        mostra.tap()
        sleep(3)
        scatta("12-mostrata-nella-galleria")
        XCTAssertTrue(app.buttons["Scatti"].firstMatch.isSelected, "non si è tornati in Scatti")
        XCTAssertFalse(app.buttons["Indietro"].firstMatch.exists, "la foto o il nodo sono rimasti aperti")
        XCTAssertTrue(app.collectionViews.firstMatch.exists)
    }

    func testIndietroNeiNodi() {
        _ = apri()
        let sezione = app.buttons["Nodi"].firstMatch
        XCTAssertTrue(sezione.waitForExistence(timeout: 10))
        sezione.tap()
        sleep(1)
        let nodo = app.buttons.matching(identifier: "nodo").firstMatch
        XCTAssertTrue(nodo.waitForExistence(timeout: 10), "nella sezione Nodi non c'è nessun nodo")
        nodo.tap()
        sleep(2)
        scatta("10-dentro-un-nodo")
        let indietro = app.buttons["Indietro"].firstMatch
        XCTAssertTrue(indietro.waitForExistence(timeout: 10), "dentro un nodo manca il tasto indietro")
        indietro.tap()
        sleep(2)
        scatta("11-tornato-ai-nodi")
        XCTAssertTrue(app.buttons.matching(identifier: "nodo").firstMatch.waitForExistence(timeout: 15),
                      "il tasto indietro del nodo non torna all'elenco dei nodi")
        XCTAssertFalse(app.buttons["Indietro"].firstMatch.exists, "dopo indietro si è ancora dentro il nodo")
        app.buttons.matching(identifier: "nodo").firstMatch.tap()
        sleep(2)
        let griglia = app.collectionViews.firstMatch
        XCTAssertTrue(griglia.waitForExistence(timeout: 10))
        griglia.swipeUp()
        sleep(1)
        scatta("11b-nodo-scorso")
        let ancora = app.buttons["Indietro"].firstMatch
        XCTAssertTrue(ancora.waitForExistence(timeout: 15), "scorrendo il tasto indietro deve restare")
        ancora.tap()
        sleep(2)
        XCTAssertTrue(app.buttons.matching(identifier: "nodo").firstMatch.waitForExistence(timeout: 15),
                      "anche dopo aver scorso indietro torna all'elenco dei nodi")
    }

    func testCuoreSulNodo() {
        _ = apri()
        app.buttons["Nodi"].firstMatch.tap()
        sleep(1)
        let nodo = app.buttons.matching(identifier: "nodo").firstMatch
        XCTAssertTrue(nodo.waitForExistence(timeout: 10))
        nodo.tap()
        sleep(2)
        let cuore = app.buttons.matching(identifier: "cuore-nodo").firstMatch
        XCTAssertTrue(cuore.waitForExistence(timeout: 10), "dentro un nodo manca il cuore in alto a destra")
        if cuore.label == "Togli dai nodi col cuore" { cuore.tap(); sleep(1) }
        cuore.tap()
        sleep(1)
        XCTAssertEqual(cuore.label, "Togli dai nodi col cuore", "il cuore non si accende")
        scatta("12-cuore-acceso")
        app.buttons["Indietro"].firstMatch.tap()
        sleep(2)
        XCTAssertTrue(app.staticTexts["COL CUORE"].waitForExistence(timeout: 15),
                      "il nodo col cuore non compare in cima ai Nodi")
        scatta("13-nodi-col-cuore")
        app.buttons.matching(identifier: "nodo").firstMatch.tap()
        sleep(2)
        let ancora = app.buttons.matching(identifier: "cuore-nodo").firstMatch
        XCTAssertTrue(ancora.waitForExistence(timeout: 10))
        ancora.tap()
        sleep(1)
        app.buttons["Indietro"].firstMatch.tap()
        sleep(2)
        XCTAssertFalse(app.staticTexts["COL CUORE"].exists, "tolto il cuore, il nodo resta in cima")
    }

    func testIlCuoreDelNodoValeAncheSeIlDitoSiMuoveUnPo() {
        _ = apri()
        app.buttons["Nodi"].firstMatch.tap()
        sleep(1)
        let nodo = app.buttons.matching(identifier: "nodo").firstMatch
        XCTAssertTrue(nodo.waitForExistence(timeout: 10))
        nodo.tap()
        sleep(2)
        let cuore = app.buttons.matching(identifier: "cuore-nodo").firstMatch
        XCTAssertTrue(cuore.waitForExistence(timeout: 10))
        let prima = cuore.label
        let da = cuore.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        da.press(forDuration: 0.05, thenDragTo: da.withOffset(CGVector(dx: 3, dy: 16)))
        sleep(1)
        XCTAssertNotEqual(cuore.label, prima, "col dito che scivola un poco il cuore non risponde")
        if cuore.label != prima { cuore.tap(); sleep(1) }
        XCTAssertEqual(cuore.label, prima)
    }

    func testScegliSiPrendeAncheAppenaFuori() {
        _ = apri()
        let scegli = app.buttons["Scegli"].firstMatch
        XCTAssertTrue(scegli.waitForExistence(timeout: 10))
        XCTAssertGreaterThanOrEqual(scegli.frame.height, 44, "Scegli si prende in meno di 44 punti")
        scegli.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0)).withOffset(CGVector(dx: 0, dy: 3)).tap()
        sleep(1)
        XCTAssertTrue(app.buttons["Annulla"].firstMatch.waitForExistence(timeout: 15), "appena sopra Scegli il tocco non vale")
        app.buttons["Annulla"].firstMatch.tap()
    }

    func testUltimaRigaSopraLaBarra() {
        let griglia = apri()
        let barra = app.tabBars.firstMatch
        XCTAssertTrue(barra.waitForExistence(timeout: 10))
        let tutte = griglia.images.matching(NSPredicate(format: "label == 'Foto'"))
        var giu: CGFloat = 0
        for n in 0..<min(tutte.count, 120) {
            let f = tutte.element(boundBy: n).frame
            if f.width > 4, f.minY < app.frame.maxY { giu = max(giu, f.maxY) }
        }
        let alto = barra.frame.minY
        let a = XCTAttachment(string: "ultima riga: \(giu) · barra: \(alto)")
        a.name = "fondo"
        a.lifetime = .keepAlways
        add(a)
        XCTAssertGreaterThan(giu, 0, "nella griglia non c'è nessuna foto")
        XCTAssertLessThanOrEqual(giu, alto + 1, "l'ultima riga non deve finire sotto la barra")
        let spazio = CGFloat(Double(griglia.value as? String ?? "") ?? -1)
        let sotto = app.frame.maxY - alto
        let b = XCTAttachment(string: "spazio sotto la griglia: \(spazio) · sotto la barra: \(sotto)")
        b.name = "spazio"
        b.lifetime = .keepAlways
        add(b)
        XCTAssertGreaterThanOrEqual(spazio, sotto, "l'ultima riga non deve finire sotto la barra")
        XCTAssertLessThanOrEqual(spazio, sotto + 12, "l'ultima riga deve stare appena sopra la barra, senza una riga vuota")
    }

    private func righe(_ griglia: XCUIElement) -> [CGFloat] {
        let tutte = griglia.images.matching(NSPredicate(format: "label == 'Foto'"))
        var su: Set<Int> = []
        for n in 0..<min(tutte.count, 80) {
            let f = tutte.element(boundBy: n).frame
            if f.width > 4, f.minY > app.frame.minY, f.maxY < app.frame.maxY { su.insert(Int((f.minY * 100).rounded())) }
        }
        return su.sorted().map { CGFloat($0) / 100 }
    }

    private func spostamento(_ prima: [CGFloat], _ dopo: [CGFloat]) -> CGFloat {
        guard !prima.isEmpty, !dopo.isEmpty else { return .greatestFiniteMagnitude }
        let y = prima[prima.count / 2]
        return dopo.min { abs($0 - y) < abs($1 - y) }! - y
    }

    func testScegliNonMuoveLaGriglia() {
        let griglia = apri()
        let barra = app.tabBars.firstMatch
        XCTAssertTrue(barra.waitForExistence(timeout: 10))
        let prima = righe(griglia)
        let spazioPrima = griglia.value as? String ?? "?"
        let barraSu = barra.frame.minY
        app.buttons["Scegli"].firstMatch.tap()
        sleep(3)
        let cuore = app.buttons.matching(NSPredicate(format: "label == 'Metti il cuore' OR label == 'Togli il cuore'")).firstMatch
        XCTAssertTrue(cuore.waitForExistence(timeout: 15))
        let scegliendo = righe(griglia)
        let spazioScegliendo = griglia.value as? String ?? "?"
        let sceltaSu = cuore.frame.minY - 5
        app.buttons["Annulla"].firstMatch.tap()
        sleep(3)
        let dopo = righe(griglia)
        let spazioDopo = griglia.value as? String ?? "?"
        let andata = spostamento(prima, scegliendo)
        let ritorno = spostamento(prima, dopo)
        let testo = "MISURA scegli · schermo \(app.frame.maxY) · cima barra \(barraSu) · cima barra scelta \(sceltaSu)"
            + " · spazio \(spazioPrima) / \(spazioScegliendo) / \(spazioDopo)"
            + " · righe prima \(prima.prefix(8)) · scegliendo \(scegliendo.prefix(8)) · dopo \(dopo.prefix(8))"
            + " · spostamento \(andata) e \(ritorno)"
        let a = XCTAttachment(string: testo)
        a.name = "misura-scegli"
        a.lifetime = .keepAlways
        add(a)
        XCTAssertEqual(spazioScegliendo, spazioPrima, "scegliendo cambia lo spazio sotto la griglia: \(testo)")
        XCTAssertEqual(spazioDopo, spazioPrima, "dopo Annulla cambia lo spazio sotto la griglia: \(testo)")
        XCTAssertLessThanOrEqual(abs(sceltaSu - barraSu), 0.5, "la barra della scelta non sta al posto della barra in basso: \(testo)")
        XCTAssertLessThanOrEqual(abs(andata), 0.5, "scegliendo la griglia si sposta: \(testo)")
        XCTAssertLessThanOrEqual(abs(ritorno), 0.5, "dopo Annulla la griglia si sposta: \(testo)")
    }

    func testScegliNonTogliRighe() {
        let griglia = apri()
        app.buttons["Scegli"].firstMatch.tap()
        sleep(2)
        let cuore = app.buttons.matching(NSPredicate(format: "label == 'Metti il cuore' OR label == 'Togli il cuore'")).firstMatch
        XCTAssertTrue(cuore.waitForExistence(timeout: 15), "scegliendo manca la barra in basso")
        let alto = cuore.frame.minY - 5
        let spazio = CGFloat(Double(griglia.value as? String ?? "") ?? -1)
        let sotto = app.frame.maxY - alto
        let a = XCTAttachment(string: "scegliendo · spazio sotto la griglia: \(spazio) · sotto la cima della barra: \(sotto)")
        a.name = "spazio-scegliendo"
        a.lifetime = .keepAlways
        add(a)
        scatta("10c-scegliendo")
        XCTAssertGreaterThanOrEqual(spazio, sotto, "scegliendo l'ultima riga non deve finire sotto la barra")
        XCTAssertLessThanOrEqual(spazio, sotto + 24, "scegliendo la griglia non deve perdere righe in fondo")
        app.buttons["Annulla"].firstMatch.tap()
    }

    func testNodiDiACasoUnLivelloAllaVolta() {
        _ = apri()
        let caso = app.buttons["A caso"].firstMatch
        XCTAssertTrue(caso.waitForExistence(timeout: 10))
        caso.tap()
        sleep(2)
        let foglio = app.scrollViews.firstMatch
        let entra = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Entra in '")).firstMatch
        var giri = 0
        while !entra.exists && giri < 4 { foglio.swipeUp(); sleep(1); giri += 1 }
        scatta("14a-a-caso-nodi")
        guard entra.exists else { return }
        entra.tap()
        sleep(1)
        scatta("14b-a-caso-dentro")
        XCTAssertTrue(app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Tutto '")).firstMatch.waitForExistence(timeout: 15),
                      "dentro un nodo manca «Tutto questo nodo»")
        let su = app.buttons["Torna a Nodi"].firstMatch
        XCTAssertTrue(su.exists, "dentro un nodo manca la strada per tornare")
        su.tap()
        sleep(1)
        XCTAssertFalse(app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Tutto '")).firstMatch.exists,
                       "la strada non torna ai nodi di partenza")
    }

    func testImpostazioniComeLeAltrePagine() {
        _ = apri()
        let ingranaggio = app.buttons["Impostazioni"].firstMatch
        XCTAssertTrue(ingranaggio.waitForExistence(timeout: 10))
        ingranaggio.tap()
        sleep(2)
        scatta("15a-impostazioni")
        let blocco = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Blocco'")).firstMatch
        XCTAssertTrue(blocco.waitForExistence(timeout: 15), "in Impostazioni manca la riga Blocco")
        XCTAssertTrue(app.descendants(matching: .any).matching(NSPredicate(format: "label == 'Vetro liquido'")).firstMatch
                        .waitForExistence(timeout: 15),
                      "in Impostazioni manca l'interruttore del vetro")
        blocco.tap()
        sleep(2)
        scatta("15b-impostazioni-blocco")
        XCTAssertTrue(app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH 'Al rientro chiede Face ID'")).firstMatch
                        .waitForExistence(timeout: 15),
                      "la pagina Blocco non si apre")
        app.buttons["Indietro"].firstMatch.tap()
        sleep(2)
        XCTAssertTrue(blocco.waitForExistence(timeout: 15), "Indietro non torna a Impostazioni")
        app.buttons["Indietro"].firstMatch.tap()
        sleep(2)
        XCTAssertTrue(app.buttons["Scatti"].firstMatch.isSelected, "Indietro non torna a Scatti")
        XCTAssertFalse(app.buttons["Indietro"].firstMatch.exists, "Impostazioni è rimasta aperta")
    }

    func testRaccolteDalCuore() {
        _ = apri()
        let raccolte = app.buttons["raccolte"].firstMatch
        XCTAssertTrue(raccolte.waitForExistence(timeout: 10))
        XCTAssertTrue(raccolte.isHittable, "il tondo col cuore deve essere in alto")
        XCTAssertTrue(senzaPillole(), "la fila con Tutte e gli anni non deve esserci")
        raccolte.tap()
        sleep(2)
        scatta("9-raccolte")
        XCTAssertFalse(app.buttons["Raccolte"].firstMatch.isHittable && app.collectionViews.count > 0
                       && !app.staticTexts["Raccolte"].exists)
    }

    func testScegliEGiorno() {
        let griglia = apri()
        controllaPeriodo("scegli")
        app.buttons["Scegli"].firstMatch.tap()
        sleep(1)
        fotoAlCentro(griglia).tap()
        sleep(1)
        scatta("10-scelta")
        XCTAssertTrue(app.staticTexts["1 scelta"].firstMatch.waitForExistence(timeout: 15))
        app.buttons["Annulla"].firstMatch.tap()
        sleep(1)
        griglia.swipeDown()
        sleep(1)
        scatta("11-scorsa")
        senzaIntestazioni("scorsa")
        controllaPeriodo("scorsa")
    }

    func testFotoApertaEUnaPerRiga() {
        if let k = app.launchArguments.firstIndex(of: "-visore.livello") { app.launchArguments[k + 1] = "0" }
        let griglia = apri()
        scatta("12-una-per-riga")
        controllaPeriodo("una per riga")
        let inizio = periodo().label
        XCTAssertTrue(raccolteVisibili(), "all'inizio il tondo delle raccolte deve essere visibile")
        XCTAssertTrue(senzaPillole(), "la fila con Tutte e gli anni non deve esserci")
        griglia.swipeDown()
        sleep(2)
        scatta("12b-indietro-nel-tempo")
        XCTAssertTrue(raccolteVisibili(), "scorrendo il tondo delle raccolte resta")
        XCTAssertEqual(app.staticTexts["titolo"].firstMatch.label, "Scatti", "il titolo resta sopra")
        controllaPeriodo("indietro nel tempo")
        let a = XCTAttachment(string: "prima: \(inizio) · dopo: \(periodo().label)")
        a.name = "date"
        a.lifetime = .keepAlways
        add(a)
        for _ in 0..<4 {
            griglia.swipeUp(velocity: .fast)
            sleep(1)
        }
        sleep(1)
        scatta("12c-di-nuovo-in-fondo")
        XCTAssertTrue(raccolteVisibili(), "tornati all'inizio il tondo delle raccolte c'è ancora")
        griglia.pinch(withScale: 0.5, velocity: -1)
        sleep(1)
        scatta("13-tre-per-riga")
        let prima = fotoAlCentro(griglia)
        descrivi("gerarchia-prima-del-tocco")
        prima.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        sleep(3)
        scatta("14-foto-aperta")
        descrivi("gerarchia-foto-aperta")
        for n in 0..<4 {
            app.scrollViews.firstMatch.swipeLeft(velocity: .fast)
            sleep(2)
            scatta("15-foto-\(n)")
            if n == 0 { descrivi("gerarchia-dopo-scorsa") }
        }
        let striscia = app.scrollViews.element(boundBy: 1).images
        if striscia.count > 2 {
            striscia.element(boundBy: 2).tap()
            sleep(2)
            scatta("16-dalla-striscia")
            descrivi("gerarchia-dalla-striscia")
        }
    }
}
