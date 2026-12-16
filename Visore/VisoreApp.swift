import LocalAuthentication
import SwiftUI
import UIKit
import VisoreKit

@main
struct VisoreApp: App {
    @UIApplicationDelegateAdaptor(Delegato.self) private var delegato
    @StateObject private var stato = StatoVisore()
    @StateObject private var cattura = Cattura()
    @StateObject private var diario = Diario()
    @Environment(\.scenePhase) private var fase

    init() {
        StatoVisore.pulisciGliAvanzi()
        Suono.avvio()
    }

    var body: some Scene {
        WindowGroup {
            Group {
                if let pacchetto = stato.pacchetto, let cassetto = stato.cassetto {
                    Galleria(pacchetto: pacchetto)
                        .environmentObject(cassetto)
                } else {
                    Sblocco()
                }
            }
            .overlay { if fase != .active && stato.pacchetto != nil { Copertura() } }
            .overlay { if cattura.inCorso { CoperturaCattura() } }
            .environmentObject(stato)
            .tint(Tinta.accento)
            .onAppear {
                Deposito.prepara()
                Scudo.copriTutto()
                cattura.segui()
                cattura.guarda()
            }
            .onChange(of: stato.pacchetto != nil) { _, aperto in
                if aperto { diario.inizia() }
            }
            .onChange(of: fase) { _, nuova in
                if nuova == .background {
                    Suono.scelta = nil
                    diario.finisci(in: stato.cassetto)
                    stato.chiudi()
                }
                if nuova == .active {
                    Scudo.copriTutto()
                    cattura.guarda()
                    stato.rientro()
                }
            }
        }
    }
}

struct Copertura: View {
    var body: some View {
        ZStack {
            Tinta.fondo.ignoresSafeArea()
            VStack(spacing: 14) {
                Lucchetto(aperto: false)
                Text("Visore").font(Carattere.grande).foregroundStyle(Tinta.ink)
            }
        }
    }
}

enum Attesa {
    static let errori = "visore.password.errori"
    static let fino = "visore.password.attesa"

    static func secondi(dopoErrori n: Int) -> TimeInterval {
        guard n > 0 else { return 0 }
        return min(2 * pow(2, Double(n - 1)), 3600)
    }

    static var finoA: Date? {
        guard let quando = UserDefaults.standard.object(forKey: fino) as? Date, quando > Date() else { return nil }
        return quando
    }

    static func sbagliata() -> Date {
        let d = UserDefaults.standard
        let n = d.integer(forKey: errori) + 1
        let quando = Date().addingTimeInterval(secondi(dopoErrori: n))
        d.set(n, forKey: errori)
        d.set(quando, forKey: fino)
        return quando
    }

    static func giusta() {
        UserDefaults.standard.removeObject(forKey: errori)
        UserDefaults.standard.removeObject(forKey: fino)
    }
}

@MainActor
final class StatoVisore: ObservableObject {
    @Published var pacchetto: Pacchetto?
    @Published var cassetto: Cassetto?
    @Published var errore: String?
    @Published var avviso: String?
    @Published var occupato = false
    @Published var aggiorno = false
    @Published var attesaFino: Date? = Attesa.finoA
    private var faceIDDaChiedere = true

    nonisolated static func pulisciGliAvanzi() {
        let cartella = FileManager.default.temporaryDirectory
        let dentro = (try? FileManager.default.contentsOfDirectory(at: cartella, includingPropertiesForKeys: nil)) ?? []
        for file in dentro where ["db", "mov"].contains(file.pathExtension) {
            try? FileManager.default.removeItem(at: file)
        }
        VideoInChiaro.pulisci()
        Deposito.scarta(Deposito.arrivo)
        Deposito.scarta(Deposito.arrivoDiPrima)
        Privato.ripulisciLeImpostazioni()
    }

    func apri(sorgente: URL?, password: String, scritta: Bool) {
        if scritta, let fino = Attesa.finoA {
            attesaFino = fino
            return
        }
        occupato = true
        errore = nil
        Task.detached(priority: .userInitiated) {
            async let giaPronto: Pacchetto? = Deposito.c_e
                ? (try? Pacchetto(cartella: Deposito.interna, password: password)) : nil
            var nuova: URL?
            if let sorgente {
                let accesso = sorgente.startAccessingSecurityScopedResource()
                defer { if accesso { sorgente.stopAccessingSecurityScopedResource() } }
                if Deposito.serveAggiornare(da: sorgente) {
                    await MainActor.run { self.aggiorno = true }
                    nuova = try? Deposito.importa(da: sorgente)
                    await MainActor.run { self.aggiorno = false }
                    if nuova == nil && !Deposito.c_e {
                        await MainActor.run { self.errore = "Il pacchetto non si copia: controlla che sia tutto sull'iPhone e riprova."; self.occupato = false }
                        return
                    }
                }
            }
            do {
                let p: Pacchetto
                if let nuova {
                    do {
                        _ = try Pacchetto(cartella: nuova, password: password)
                    } catch {
                        Deposito.scarta(nuova)
                        throw error
                    }
                    _ = await giaPronto
                    try Deposito.sostituisci(con: nuova)
                    p = try Pacchetto(cartella: Deposito.interna, password: password)
                } else if let pronto = await giaPronto {
                    p = pronto
                } else {
                    p = try Pacchetto(cartella: Deposito.interna, password: password)
                }
                if scritta { Portachiavi.salva(password: password, cartella: sorgente) }
                await MainActor.run {
                    Attesa.giusta()
                    self.attesaFino = nil
                    self.avviso = nil
                    self.cassetto = Cassetto(pacchetto: p, dove: Deposito.ritorno(prova: false))
                    MisuraVideo.cassetto = self.cassetto
                    self.pacchetto = p
                    self.occupato = false
                }
            } catch ErroreVisore.passwordSbagliata {
                if scritta {
                    await MainActor.run { self.attesaFino = Attesa.sbagliata(); self.occupato = false }
                } else {
                    Portachiavi.dimenticaPassword()
                    await MainActor.run { self.avviso = "Scrivi la password del forziere."; self.occupato = false }
                }
            } catch ErroreVisore.versioneNuova {
                await MainActor.run { self.errore = "Il pacchetto è stato fatto da una versione più nuova. Aggiorna l'app."; self.occupato = false }
            } catch {
                await MainActor.run { self.errore = "Il pacchetto non si apre: va ricopiato dal computer."; self.occupato = false }
            }
        }
    }

    func apriProva(password: String) {
        guard let cartella = Bundle.main.url(forResource: "Prova", withExtension: nil) else { return }
        occupato = true
        errore = nil
        Task.detached(priority: .userInitiated) {
            do {
                let p = try Pacchetto(cartella: cartella, password: password)
                await MainActor.run {
                    self.avviso = nil
                    self.cassetto = Cassetto(pacchetto: p, dove: Deposito.ritorno(prova: true))
                    MisuraVideo.cassetto = self.cassetto
                    self.pacchetto = p
                    self.occupato = false
                }
            } catch {
                await MainActor.run { self.errore = "La password della prova è la frase «tre parole che ricordi», tutta minuscola e con gli spazi."; self.occupato = false }
            }
        }
    }

    func rientro() {
        guard pacchetto == nil, faceIDDaChiedere, !occupato else { return }
        faceIDDaChiedere = false
        if StatoVisore.inProva {
            apriProvaConFaceID()
            return
        }
        apriConFaceID()
    }

    nonisolated static let chiaveProva = "visore.prova"
    nonisolated static let passwordProva = "tre parole che ricordi"

    static var inProva: Bool {
        !Deposito.c_e && UserDefaults.standard.bool(forKey: chiaveProva)
    }

    func apriProvaConFaceID() {
        let contesto = LAContext()
        contesto.localizedFallbackTitle = ""
        var problema: NSError?
        guard contesto.canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: &problema) else { return }
        contesto.evaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, localizedReason: "Apri le foto finte") { ok, _ in
            Task { @MainActor in
                if ok { self.apriProva(password: StatoVisore.passwordProva) }
            }
        }
    }

    func apriConFaceID() {
        guard Deposito.c_e || Portachiavi.cartella() != nil else { return }
        guard !Deposito.inArrivo else {
            avviso = "Il pacchetto sta ancora arrivando dal computer: aspetta che finisca."
            return
        }
        guard Portachiavi.c_e, !Portachiavi.scaduta() else {
            if Portachiavi.c_e {
                Portachiavi.dimenticaPassword()
                avviso = "Sono passati sette giorni, o l'iPhone si è riavviato: scrivi la password del forziere."
            }
            return
        }
        let sorgente = Deposito.dalCavo ? nil : Portachiavi.cartella()
        Task.detached(priority: .userInitiated) {
            let lettura = Portachiavi.leggi()
            await MainActor.run {
                switch lettura {
                case .password(let password):
                    self.apri(sorgente: sorgente, password: password, scritta: false)
                case .fallita:
                    self.avviso = Portachiavi.c_e ? "Face ID non ti ha riconosciuto." : "Troppi Face ID falliti: scrivi la password del forziere."
                case .annullata:
                    break
                case .assente:
                    self.avviso = "Scrivi la password del forziere."
                }
            }
        }
    }

    func chiudi() {
        pacchetto = nil
        cassetto = nil
        Miniature.tutte.sfuma()
        Originali.tutti.sfuma()
        faceIDDaChiedere = true
    }
}

struct Lucchetto: View {
    let aperto: Bool

    var body: some View {
        Image(systemName: aperto ? "lock.open.fill" : "lock.fill")
            .font(.system(size: 28, weight: .medium))
            .foregroundStyle(Tinta.accento)
            .contentTransition(.symbolEffect(.replace))
            .frame(width: 68, height: 68)
            .background(Tinta.alone, in: RoundedRectangle(cornerRadius: 21, style: .continuous))
    }
}

struct Sblocco: View {
    @EnvironmentObject var stato: StatoVisore
    @State private var password = ""
    @State private var cartella: URL?
    @State private var scegli = false
    @State private var arriva = Deposito.inArrivo
    @State private var pronto = Deposito.c_e
    @State private var sveglio = false
    @AppStorage(StatoVisore.chiaveProva) private var prova = false
    @State private var trema = 0
    @FocusState private var scrive: Bool
    @Environment(\.verticalSizeClass) private var altezza

    var body: some View {
        GeometryReader { g in
            ScrollView {
                Group {
                    if altezza == .compact {
                        HStack(alignment: .center, spacing: 48) {
                            marchio(allineato: .leading)
                            modulo.frame(maxWidth: 360)
                        }
                    } else {
                        VStack(spacing: 26) {
                            marchio(allineato: .center)
                            modulo.frame(maxWidth: 360)
                        }
                    }
                }
                .padding(.horizontal, 28)
                .padding(.vertical, 24)
                .frame(maxWidth: .infinity, minHeight: g.size.height)
            }
            .scrollBounceBehavior(.basedOnSize)
            .onAppear {
                if Deposito.c_e {
                    prova = false
                } else if prova {
                    password = StatoVisore.passwordProva
                }
            }
            .scrollDismissesKeyboard(.interactively)
        }
        .background(Tinta.fondo.ignoresSafeArea())
        .onAppear { if UIApplication.shared.applicationState == .active { stato.rientro() } }
        .onChange(of: stato.attesaFino) { _, nuovo in if nuovo != nil { trema += 1 } }
        .fileImporter(isPresented: $scegli, allowedContentTypes: [.folder]) { esito in
            if case .success(let url) = esito { cartella = url }
        }
        .task {
            proteggi()
            while !Task.isCancelled {
                guardaIlDeposito()
                try? await Task.sleep(for: .seconds(2))
            }
        }
        .onDisappear { tieniSveglio(false) }
    }

    private func proteggi() {
        Task.detached(priority: .utility) { Deposito.proteggi() }
    }

    private func tieniSveglio(_ si: Bool) {
        guard si != sveglio else { return }
        sveglio = si
        UIApplication.shared.isIdleTimerDisabled = si
    }

    private func guardaIlDeposito() {
        let nuovoArriva = Deposito.inArrivo
        let nuovoPronto = Deposito.c_e
        tieniSveglio(nuovoArriva)
        guard nuovoArriva != arriva || nuovoPronto != pronto else { return }
        if nuovoPronto && !nuovoArriva { proteggi() }
        withAnimation(Moto.passo) {
            arriva = nuovoArriva
            pronto = nuovoPronto
            if nuovoPronto && !nuovoArriva { prova = false }
        }
    }

    private func marchio(allineato: HorizontalAlignment) -> some View {
        VStack(alignment: allineato, spacing: 12) {
            Lucchetto(aperto: stato.pacchetto != nil)
            Text("Visore").font(Carattere.grande).foregroundStyle(Tinta.ink)
            if let scade = Firma.scadenza() {
                Text(Firma.aParole(fino: scade)).font(Carattere.minore).foregroundStyle(Tinta.tenue)
                    .multilineTextAlignment(allineato == .center ? .center : .leading)
            }
        }
    }

    private var modulo: some View {
        VStack(spacing: 12) {
            if !Scudo.attivo {
                VStack(spacing: 8) {
                    Text("Su questa versione di iOS il blocco degli screenshot ha fatto chiudere il Visore, quindi adesso è spento: gli screenshot mostrerebbero le foto.")
                        .font(.system(size: 13)).foregroundStyle(Tinta.male).multilineTextAlignment(.center)
                    Button("Riprova il blocco alla prossima apertura") { Scudo.riprova() }
                        .font(.system(size: 13, weight: .medium))
                }
                .carta(12)
            }
            if prova {
                Text("Prova con 5 foto finte. La password è già scritta: è la frase «tre parole che ricordi». Tocca Apri.")
                    .font(.system(size: 14)).foregroundStyle(Tinta.tenue).multilineTextAlignment(.center)
            } else if let cartella {
                Button { scegli = true } label: {
                    Label(cartella.lastPathComponent, systemImage: "folder.fill")
                        .lineLimit(1)
                }
                .buttonStyle(TastoBordo())
            } else if arriva {
                HStack(spacing: 8) {
                    ProgressView()
                    Text("Il pacchetto sta arrivando dal computer col cavo.")
                        .font(.system(size: 14)).foregroundStyle(Tinta.tenue)
                }
                Text("Lascia l'iPhone attaccato e il Visore aperto: lo schermo resta acceso da solo e quando ha finito si apre qui.")
                    .font(.system(size: 14)).foregroundStyle(Tinta.tenue).multilineTextAlignment(.center)
            } else if !pronto {
                Text("Attacca l'iPhone al computer col cavo e premi «Prepara e copia col cavo»: il pacchetto arriva qui da solo.")
                    .font(.system(size: 14)).foregroundStyle(Tinta.tenue).multilineTextAlignment(.center)
            }
            SecureField("", text: $password, prompt: Text("Password del forziere").foregroundStyle(Tinta.tenue))
                .textContentType(.password)
                .submitLabel(.go)
                .onSubmit(apri)
                .focused($scrive)
                .multilineTextAlignment(.center)
                .font(.system(size: 16))
                .foregroundStyle(Tinta.ink)
                .frame(height: 50)
                .padding(.horizontal, 14)
                .background(Tinta.superficie, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .stroke(scrive ? Tinta.accento : Tinta.lineaForte, lineWidth: scrive ? 1 : 0.5))
                .overlay(RoundedRectangle(cornerRadius: 17, style: .continuous).stroke(Tinta.alone, lineWidth: 3)
                    .padding(-3).opacity(scrive ? 1 : 0))
                .animation(Moto.gesto, value: scrive)
                .keyframeAnimator(initialValue: CGFloat(0), trigger: trema) { vista, x in
                    vista.offset(x: x)
                } keyframes: { _ in
                    KeyframeTrack {
                        LinearKeyframe(-9, duration: 0.07)
                        LinearKeyframe(9, duration: 0.07)
                        LinearKeyframe(-7, duration: 0.07)
                        LinearKeyframe(7, duration: 0.07)
                        LinearKeyframe(0, duration: 0.07)
                    }
                }
            TastoApri(fino: prova ? nil : stato.attesaFino,
                      lavora: stato.occupato,
                      spento: (!prova && cartella == nil && (!pronto || arriva)) || password.count < 8 || stato.occupato,
                      azione: apri)
            if prova && !Deposito.c_e {
                Button { stato.apriProvaConFaceID() } label: { Label("Apri con Face ID", systemImage: "faceid") }
                    .buttonStyle(TastoBordo())
                    .disabled(stato.occupato)
            }
            if !prova && Portachiavi.c_e && !Portachiavi.scaduta() {
                Button { stato.apriConFaceID() } label: { Label("Apri con Face ID", systemImage: "faceid") }
                    .buttonStyle(TastoBordo())
                    .disabled(stato.occupato)
            }
            if !prova && !pronto && !arriva && cartella == nil {
                Button("Il pacchetto è in un'altra cartella") { scegli = true }
                    .font(.system(size: 14))
                    .foregroundStyle(Tinta.tenue)
                    .underline()
                    .disabled(stato.occupato)
            }
            if !pronto {
                Button(prova ? "Torna al mio pacchetto" : "Prova con le foto finte") {
                    withAnimation(Moto.passo) { prova.toggle() }
                    password = prova ? StatoVisore.passwordProva : ""
                }
                .font(.system(size: 14))
                .foregroundStyle(Tinta.tenue)
                .underline()
                .padding(.top, 2)
                .disabled(stato.occupato)
            }
            if stato.aggiorno {
                HStack(spacing: 8) {
                    ProgressView()
                    Text("Copio il pacchetto nuovo…").font(.system(size: 14)).foregroundStyle(Tinta.tenue)
                }
            }
            if let avviso = stato.avviso {
                Text(avviso).font(.system(size: 14)).foregroundStyle(Tinta.tenue).multilineTextAlignment(.center)
                    .transition(.opacity)
            }
            if let errore = stato.errore {
                Text(errore).font(.system(size: 14)).foregroundStyle(Tinta.male).multilineTextAlignment(.center)
                    .transition(.opacity)
            }
        }
        .animation(Moto.passo, value: stato.avviso)
        .animation(Moto.passo, value: stato.errore)
    }

    private func apri() {
        guard password.count >= 8, !stato.occupato else {
            trema += 1
            return
        }
        scrive = false
        if prova {
            stato.apriProva(password: password)
            return
        }
        guard cartella != nil || (pronto && !arriva) else { return }
        stato.apri(sorgente: cartella ?? (Deposito.dalCavo ? nil : Portachiavi.cartella()),
                   password: password, scritta: true)
    }
}

struct TastoApri: View {
    let fino: Date?
    let lavora: Bool
    let spento: Bool
    let azione: () -> Void
    @State private var inizio = Date()
    @State private var riempi: CGFloat = 0

    var body: some View {
        TimelineView(.periodic(from: .now, by: 0.1)) { orologio in
            let resta = fino.map { max(0, $0.timeIntervalSince(orologio.date)) } ?? 0
            let totale = max(fino.map { $0.timeIntervalSince(inizio) } ?? 1, 0.1)
            Button(action: azione) {
                Text(resta > 0 ? "Apri fra \(Int(resta.rounded(.up))) s" : lavora ? "Controllo…" : "Apri")
                    .monospacedDigit()
                    .contentTransition(.numericText())
            }
            .buttonStyle(TastoPieno())
            .overlay(alignment: .leading) {
                GeometryReader { g in
                    let parte = resta > 0 ? 1 - resta / totale : (lavora ? riempi : 0)
                    Rectangle().fill(Tinta.suAccento.opacity(0.22))
                        .frame(width: g.size.width * parte)
                }
                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                .allowsHitTesting(false)
            }
            .disabled(spento || resta > 0)
        }
        .onChange(of: fino) { _, _ in inizio = Date() }
        .onChange(of: lavora) { _, si in
            riempi = 0
            if si { withAnimation(.easeOut(duration: 2.4)) { riempi = 0.92 } }
        }
    }
}

enum Sezione: String, CaseIterable, Identifiable {
    case foto, nodi, persone
    var id: String { rawValue }

    var nome: String {
        switch self {
        case .foto: return "Scatti"
        case .nodi: return "Nodi"
        case .persone: return "Persone"
        }
    }

    var simbolo: String {
        switch self {
        case .foto: return "photo.on.rectangle"
        case .nodi: return "square.grid.2x2"
        case .persone: return "person.2"
        }
    }
}

@MainActor
final class Interfaccia: ObservableObject {
    @Published var scegliendo = false
    @Published var impostazioni = false
    @Published var cerca = false
    @Published var casuale = false
    @Published var giroCasuale: GiroCasuale?
    @Published var inGalleria: Scatto?
    @Published var daCentrare: Scatto?
    var ricetta = Ricetta()
    var inAttesa: GiroCasuale?
}

struct Galleria: View {
    let pacchetto: Pacchetto
    @EnvironmentObject var cassetto: Cassetto
    @StateObject private var interfaccia = Interfaccia()
    @StateObject private var annunci = Annunci()
    @State private var qui: Sezione = .foto
    @State private var strade: [Sezione: NavigationPath] = [:]
    @State private var stradaCerca = NavigationPath()
    @State private var cima: [Sezione: Int] = [:]
    @AppStorage(Giro.chiave) private var giroVisto = false

    var body: some View {
        TabView(selection: scelta) {
            ForEach(Sezione.allCases) { s in
                Tab(s.nome, systemImage: s.simbolo, value: s) {
                    NavigationStack(path: strada(s)) {
                        radice(s)
                            .destinazioni(pacchetto)
                    }
                    .environment(\.vaiA) { strade[s, default: NavigationPath()].spingi($0) }
                    .environment(\.torna) { if strade[s]?.isEmpty == false { strade[s]?.removeLast() } }
                    .toolbar(interfaccia.scegliendo ? .hidden : .visible, for: .tabBar)
                }
            }
        }
        .tint(Tinta.accento)
        .sensoryFeedback(.selection, trigger: qui)
        .overlay(alignment: .bottom) {
            if !interfaccia.scegliendo, let scade = Firma.scadenza(), Firma.giorni(fino: scade) <= 2 {
                Text(Firma.aParole(fino: scade) + (scade > Date() && Firma.giorni(fino: scade) >= 1 ? " Rinnovala con AltStore sul portatile." : ""))
                    .font(.system(size: 12.5, weight: .semibold))
                    .foregroundStyle(Tinta.suAccento)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 14).padding(.vertical, 7)
                    .background(Tinta.attenzione, in: Capsule())
                    .padding(.horizontal, 24)
                    .padding(.bottom, 64)
                    .allowsHitTesting(false)
            }
        }
        .animation(Moto.passo, value: interfaccia.scegliendo)
        .background(Tinta.fondo.ignoresSafeArea())
        .environmentObject(interfaccia)
        .environmentObject(annunci)
        .modifier(ConAnnunci(annunci: annunci, sopra: interfaccia.scegliendo ? 72 : 76))
        .sheet(isPresented: $interfaccia.impostazioni) {
            NavigationStack { ImpostazioniVista(pacchetto: pacchetto).destinazioni(pacchetto) }
                .environmentObject(cassetto).foglioStile()
        }
        .sheet(isPresented: $interfaccia.casuale, onDismiss: {
            guard let g = interfaccia.inAttesa else { return }
            interfaccia.inAttesa = nil
            interfaccia.giroCasuale = g
        }) {
            SceltaCasuale(pacchetto: pacchetto, iniziale: interfaccia.ricetta) { r in
                interfaccia.ricetta = r
                interfaccia.inAttesa = GiroCasuale(ricetta: r)
            }
            .foglioStile()
        }
        .fullScreenCover(item: $interfaccia.giroCasuale) { g in
            MostraCasuale(pacchetto: pacchetto, ricetta: g.ricetta)
                .environmentObject(cassetto)
                .environmentObject(interfaccia)
        }
        .fullScreenCover(isPresented: $interfaccia.cerca, onDismiss: { stradaCerca = NavigationPath() }) {
            NavigationStack(path: $stradaCerca) {
                Cerca(pacchetto: pacchetto, chiudi: { interfaccia.cerca = false })
                    .destinazioni(pacchetto)
            }
            .environment(\.vaiA) { stradaCerca.spingi($0) }
            .environment(\.torna) { if !stradaCerca.isEmpty { stradaCerca.removeLast() } }
            .environmentObject(cassetto)
            .environmentObject(interfaccia)
            .environmentObject(annunci)
            .modifier(ConAnnunci(annunci: annunci, sopra: 24))
            .tint(Tinta.accento)
        }
        .fullScreenCover(isPresented: Binding(get: { !giroVisto && !interfaccia.impostazioni },
                                              set: { if !$0 { giroVisto = true } })) {
            GiroDiBenvenuto { giroVisto = true }
        }
        .alert("Attenzione", isPresented: Binding(get: { cassetto.guaio != nil }, set: { if !$0 { cassetto.guaio = nil } })) {
            Button("OK") { cassetto.guaio = nil }
        } message: {
            Text(cassetto.guaio ?? "")
        }
        .onChange(of: interfaccia.inGalleria) { _, s in
            guard let s else { return }
            interfaccia.inGalleria = nil
            interfaccia.giroCasuale = nil
            interfaccia.cerca = false
            Task { @MainActor in
                for _ in 0..<20 where cassetto.aperta {
                    try? await Task.sleep(for: .milliseconds(50))
                }
                strade[.foto] = NavigationPath()
                qui = .foto
                interfaccia.daCentrare = s
            }
        }
    }

    private var scelta: Binding<Sezione> {
        Binding(get: { qui }, set: { nuova in
            if nuova == qui {
                if strade[nuova]?.isEmpty == false { strade[nuova] = NavigationPath() } else { cima[nuova, default: 0] += 1 }
            } else {
                qui = nuova
            }
        })
    }

    private func strada(_ s: Sezione) -> Binding<NavigationPath> {
        Binding(get: { strade[s] ?? NavigationPath() }, set: { strade[s] = $0 })
    }

    @ViewBuilder
    private func radice(_ s: Sezione) -> some View {
        switch s {
        case .foto:
            GrigliaGiorni(pacchetto: pacchetto, titolo: "Scatti", radice: true, cima: cima[.foto] ?? 0)
        case .nodi:
            Albero(pacchetto: pacchetto, cima: cima[.nodi] ?? 0)
        case .persone:
            Persone(pacchetto: pacchetto, cima: cima[.persone] ?? 0)
        }
    }
}

struct AzioniDiTesta: View {
    var raccolte = false
    @EnvironmentObject var interfaccia: Interfaccia
    @Environment(\.vaiA) private var vai

    var body: some View {
        GruppoDiVetro {
            HStack(spacing: 2) {
                if raccolte {
                    Tondo(simbolo: "heart", etichetta: "Raccolte", presa: true) { vai?(TutteLeRaccolte()) }
                        .accessibilityIdentifier("raccolte")
                }
                Tondo(simbolo: "magnifyingglass", etichetta: "Cerca", presa: true) { interfaccia.cerca = true }
                Tondo(simbolo: "gearshape", etichetta: "Impostazioni", presa: true) {
                    if let vai { vai(QualiImpostazioni()) } else { interfaccia.impostazioni = true }
                }
                TastoCasuale { interfaccia.casuale = true }
                    .padding(.leading, 5)
            }
        }
    }
}

extension View {
    func destinazioni(_ pacchetto: Pacchetto) -> some View {
        navigationDestination(for: Nodo.self) { NodoVista(pacchetto: pacchetto, nodo: $0) }
            .navigationDestination(for: Persona.self) { PersonaVista(pacchetto: pacchetto, persona: $0) }
            .navigationDestination(for: Oggetto.self) { OggettoVista(pacchetto: pacchetto, oggetto: $0) }
            .navigationDestination(for: Coppia.self) { CoppiaVista(pacchetto: pacchetto, coppia: $0) }
            .navigationDestination(for: TutteLeRaccolte.self) { _ in RaccolteVista(pacchetto: pacchetto) }
            .navigationDestination(for: QualeRaccolta.self) { RaccoltaVista(pacchetto: pacchetto, quale: $0) }
            .navigationDestination(for: QualiImpostazioni.self) { ImpostazioniVista(pacchetto: pacchetto, quali: $0) }
    }
}
