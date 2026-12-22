import ImageIO
import SwiftUI
import UIKit
import UniformTypeIdentifiers
import VisoreKit

final class Miniature {
    static let tutte = Miniature()
    static let scalini: [CGFloat] = [96, 200, 400, 640, 1400]
    private let cache = NSCache<NSString, UIImage>()

    init() {
        let mega: UInt64 = 1024 * 1024
        let ventesimo: UInt64 = ProcessInfo.processInfo.physicalMemory / 20
        let almeno: UInt64 = max(160 * mega, ventesimo)
        let limite: UInt64 = min(400 * mega, almeno)
        cache.totalCostLimit = Int(limite)
    }

    func sfuma() { cache.removeAllObjects() }

    static func scalino(_ lato: CGFloat) -> CGFloat {
        scalini.first { $0 >= lato } ?? scalini[scalini.count - 1]
    }

    private func chiave(_ posto: String, _ scalino: CGFloat) -> NSString {
        "\(posto)#\(Int(scalino))" as NSString
    }

    func pronta(_ posto: String) -> UIImage? {
        for b in Miniature.scalini.reversed() {
            if let fatta = cache.object(forKey: chiave(posto, b)) { return fatta }
        }
        return nil
    }

    func pronta(_ posto: String, lato: CGFloat) -> UIImage? {
        let serve = Miniature.scalino(lato)
        for b in Miniature.scalini where b >= serve {
            if let fatta = cache.object(forKey: chiave(posto, b)) { return fatta }
        }
        return nil
    }

    func carica(_ pacchetto: Pacchetto, _ posto: String, lato: CGFloat,
                annullabile: Bool = false) async -> UIImage? {
        if let fatta = pronta(posto, lato: lato) { return fatta }
        let scalino = Miniature.scalino(lato)
        let lavoro = Task.detached(priority: .userInitiated) { () -> UIImage? in
            if annullabile, Task.isCancelled { return nil }
            guard let dati = try? pacchetto.apri(posto) else { return nil }
            if annullabile, Task.isCancelled { return nil }
            guard let fonte = CGImageSourceCreateWithData(dati as CFData, nil) else { return nil }
            let opzioni: [CFString: Any] = [
                kCGImageSourceCreateThumbnailFromImageAlways: true,
                kCGImageSourceCreateThumbnailWithTransform: true,
                kCGImageSourceThumbnailMaxPixelSize: scalino,
                kCGImageSourceShouldCacheImmediately: true,
            ]
            guard let cg = CGImageSourceCreateThumbnailAtIndex(fonte, 0, opzioni as CFDictionary) else { return nil }
            return UIImage(cgImage: cg)
        }
        let immagine: UIImage?
        if annullabile {
            immagine = await withTaskCancellationHandler {
                await lavoro.value
            } onCancel: {
                lavoro.cancel()
            }
        } else {
            immagine = await lavoro.value
        }
        if let immagine {
            cache.setObject(immagine, forKey: chiave(posto, scalino),
                            cost: Int(immagine.size.width * immagine.size.height * immagine.scale * immagine.scale * 4))
        }
        return immagine
    }
}

struct GruppoDelGiorno: Identifiable {
    let giorno: String?
    var scatti: [Scatto]
    var per = 10
    var id: String { "\(per)-" + (giorno ?? "senza-data") }
}

enum Testi {
    static let lettura: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd"
        return f
    }()

    static func giorno(_ testo: String?) -> String {
        guard let testo, let data = lettura.date(from: testo) else { return "Senza data" }
        let anno = Calendar.current.component(.year, from: data)
        let questo = Calendar.current.component(.year, from: Date())
        var stile = Date.FormatStyle().day().month(.wide).locale(Locale(identifier: "it_IT"))
        if anno != questo { stile = stile.year() }
        if Calendar.current.isDateInToday(data) { return "Oggi" }
        if Calendar.current.isDateInYesterday(data) { return "Ieri" }
        return data.formatted(stile)
    }

    static func mese(_ testo: String) -> String {
        guard let data = lettura.date(from: testo) else { return testo }
        return data.formatted(Date.FormatStyle().month(.wide).year().locale(Locale(identifier: "it_IT")))
            .capitalized(with: Locale(identifier: "it_IT"))
    }

    static let mesiCorti = ["Gen", "Feb", "Mar", "Apr", "Mag", "Giu", "Lug", "Ago", "Set", "Ott", "Nov", "Dic"]

    static func tempo(_ chiave: String?, _ per: Int) -> String {
        guard let chiave else { return "Senza data" }
        let anno = String(chiave.prefix(4))
        guard per > 4, chiave.count >= 7, let m = Int(chiave.dropFirst(5).prefix(2)), (1...12).contains(m) else {
            return anno
        }
        return "\(mesiCorti[m - 1]) \(anno)"
    }

    private static func pezzi(_ testo: String) -> (anno: Int, mese: Int?, giorno: Int?)? {
        let parti = testo.prefix(10).split(separator: "-")
        guard let primo = parti.first, let anno = Int(primo) else { return nil }
        var mese: Int?
        if parti.count > 1, let m = Int(parti[1]), (1...12).contains(m) { mese = m }
        var giorno: Int?
        if mese != nil, parti.count > 2, let g = Int(parti[2]), (1...31).contains(g) { giorno = g }
        return (anno, mese, giorno)
    }

    static func arco(_ dal: String?, _ al: String?, _ per: Int) -> String {
        guard let primo = dal ?? al, let ultimo = al ?? dal,
              let a = pezzi(primo), let b = pezzi(ultimo) else { return "Senza data" }
        guard per > 4, let m1 = a.mese, let m2 = b.mese else {
            return a.anno == b.anno ? "\(a.anno)" : "\(a.anno)–\(b.anno)"
        }
        let n1 = mesiCorti[m1 - 1]
        let n2 = mesiCorti[m2 - 1]
        guard per > 7, let g1 = a.giorno, let g2 = b.giorno else {
            if a.anno != b.anno { return "\(n1) \(a.anno) – \(n2) \(b.anno)" }
            return m1 == m2 ? "\(n2) \(b.anno)" : "\(n1)–\(n2) \(b.anno)"
        }
        if a.anno != b.anno { return "\(g1) \(n1) \(a.anno) – \(g2) \(n2) \(b.anno)" }
        if m1 != m2 { return "\(g1) \(n1) – \(g2) \(n2) \(b.anno)" }
        return g1 == g2 ? "\(g2) \(n2) \(b.anno)" : "\(g1)–\(g2) \(n2) \(b.anno)"
    }

    static func numero(_ n: Int) -> String {
        n.formatted(.number.locale(Locale(identifier: "it_IT")))
    }

    static func foto(_ n: Int) -> String {
        n == 1 ? "1 foto" : "\(numero(n)) foto"
    }

    static func periodo(_ dal: String?, _ al: String?) -> String? {
        let a = dal.map { String($0.prefix(4)) }
        let b = al.map { String($0.prefix(4)) }
        switch (a, b) {
        case let (a?, b?): return a == b ? a : "\(a)–\(b)"
        case let (a?, nil): return a
        case let (nil, b?): return b
        default: return nil
        }
    }

    static func istante(_ testo: String) -> String {
        guard let data = ISO8601DateFormatter().date(from: testo) else { return testo }
        return data.formatted(Date.FormatStyle(date: .long, time: .shortened).locale(Locale(identifier: "it_IT")))
    }

    static func ora(_ testo: String?) -> String? {
        guard let testo, testo.count >= 16 else { return nil }
        let i = testo.index(testo.startIndex, offsetBy: 11)
        let ora = String(testo[i..<testo.index(i, offsetBy: 5)])
        return ora.count == 5 && ora.dropFirst(2).hasPrefix(":") ? ora : nil
    }

    static func luoghi(_ nomi: [String]) -> String? {
        switch nomi.count {
        case 0: return nil
        case 1, 2: return nomi.joined(separator: " · ")
        default: return nomi.prefix(2).joined(separator: " · ") + " e altri \(nomi.count - 2)"
        }
    }

    static func durata(_ ms: Int?) -> String {
        let s = max(0, (ms ?? 0) / 1000)
        return s >= 3600 ? String(format: "%d:%02d:%02d", s / 3600, s / 60 % 60, s % 60)
                         : String(format: "%d:%02d", s / 60, s % 60)
    }
}

@MainActor
final class Elenco: ObservableObject {
    @Published private(set) var scatti: [Scatto] = []
    @Published private(set) var finiti = false
    let pagina = 600
    let giorni: [Giorno]
    let perGiorno: [String: Giorno]
    private let prendi: (Int, Int) -> [Scatto]

    init(archivio: Archivio, filtro: Filtro) {
        prendi = { quanti, dopo in (try? archivio.scatti(filtro: filtro, limite: quanti, dopo: dopo)) ?? [] }
        let giorni = (try? archivio.giorni(filtro: filtro)) ?? []
        self.giorni = giorni
        perGiorno = Dictionary(giorni.compactMap { g in g.giorno.map { ($0, g) } }, uniquingKeysWith: { a, _ in a })
        altri()
    }

    var totale: Int { giorni.reduce(0) { $0 + $1.quanti } }

    func altri() {
        guard !finiti else { return }
        let nuovi = prendi(pagina, scatti.count)
        finiti = nuovi.count < pagina
        scatti += nuovi
    }

    func almeno(_ quanti: Int) {
        let mancano = quanti - scatti.count
        guard !finiti, mancano > 0 else { return }
        let nuovi = prendi(mancano, scatti.count)
        finiti = nuovi.count < mancano
        scatti += nuovi
    }

    var linea: Linea { Linea(giorni.compactMap { g in g.giorno.map { ($0, g.quanti) } }) }
}

struct Linea {
    let giorni: [String]
    let prima: [Int]
    let totale: Int

    init(_ tappe: [(String, Int)]) {
        var giorni: [String] = []
        var prima: [Int] = []
        var somma = 0
        for (g, n) in tappe where n > 0 {
            giorni.append(g)
            prima.append(somma)
            somma += n
        }
        self.giorni = giorni
        self.prima = prima
        totale = somma
    }

    func indice(a frazione: CGFloat) -> Int? {
        guard totale > 0 else { return nil }
        let quanti = Int(min(0.9999, max(0, frazione)) * CGFloat(totale))
        var basso = 0
        var alto = prima.count - 1
        while basso < alto {
            let mezzo = (basso + alto + 1) / 2
            if prima[mezzo] <= quanti { basso = mezzo } else { alto = mezzo - 1 }
        }
        return basso
    }

    struct Anno: Hashable {
        let anno: String
        let frazione: CGFloat
    }

    var anni: [Anno] {
        var uscita: [Anno] = []
        for (i, g) in giorni.enumerated() {
            let anno = String(g.prefix(4))
            if uscita.last?.anno != anno {
                uscita.append(Anno(anno: anno, frazione: CGFloat(prima[i]) / CGFloat(max(1, totale))))
            }
        }
        return uscita
    }
}

struct GrigliaGiorni: View {
    let pacchetto: Pacchetto
    let titolo: String
    let sottotitolo: String?
    let radice: Bool
    let cima: Int
    let testa: AnyView?
    let menu: AnyView?
    let vuota: String
    let raccolta: Int64?
    let conIndietro: Bool
    @EnvironmentObject var cassetto: Cassetto
    @EnvironmentObject var interfaccia: Interfaccia
    @EnvironmentObject var annunci: Annunci
    @Environment(\.dismiss) private var indietro
    @Environment(\.vaiA) private var vaiA
    @Environment(\.torna) private var tornaNellaStrada
    @StateObject private var elenco: Elenco
    @State private var scelti: Set<Int64>?
    @State private var chiedeTogli = false
    @AppStorage("visore.livello") private var livello = 1
    @AppStorage("visore.proporzioni") private var proporzioni = false
    @State private var visto: Int64 = 0
    @State private var sottoBarra: CGFloat = 94
    @State private var sottoVisto: CGFloat = 94
    @State private var fondoFermo = false
    @State private var altaScelta: CGFloat = 60
    @State private var timone = Timone()
    @State private var etichetta: String?
    @State private var giu = true
    @State private var anteprima: Scatto?
    @State private var compatta = false
    @State private var altoTesta: CGFloat = 0
    @State private var dal: String?
    @State private var al: String?
    @State private var conPeriodo = false

    static let livelli = GrigliaController.livelli
    static let prefissi = GrigliaController.prefissi

    init(pacchetto: Pacchetto, filtro: Filtro = Filtro(), titolo: String, sottotitolo: String? = nil,
         radice: Bool = false, cima: Int = 0, testa: AnyView? = nil, menu: AnyView? = nil,
         raccolta: Int64? = nil, vuota: String = "Qui non ci sono foto.", conIndietro: Bool = true) {
        self.conIndietro = conIndietro
        self.pacchetto = pacchetto
        self.titolo = titolo
        self.sottotitolo = sottotitolo
        self.radice = radice
        self.cima = cima
        self.testa = testa
        self.menu = menu
        self.raccolta = raccolta
        self.vuota = vuota
        _elenco = StateObject(wrappedValue: Elenco(archivio: pacchetto.archivio, filtro: filtro))
    }

    var body: some View {
        let i = min(max(livello, 0), GrigliaGiorni.livelli.count - 1)
        let per = GrigliaGiorni.prefissi[i]
        let linea = elenco.linea
        ZStack {
            GrigliaNativa(pacchetto: pacchetto, scatti: elenco.scatti, finiti: elenco.finiti,
                          perGiorno: elenco.perGiorno, livello: i, proporzioni: proporzioni,
                          cuori: cassetto.cuori, scelti: scelti, visto: visto,
                          cima: comeIPhone ? AnyView(vuotoIPhone) : AnyView(sopra(linea)),
                          fondo: max(sottoBarra, scelti == nil ? 0 : altaScelta + piedeScelta) + 6, timone: timone, azioni: azioniGriglia(linea),
                          rovescio: comeIPhone, sottoTesta: comeIPhone ? altoTesta : 0)
                .ignoresSafeArea(.container, edges: .vertical)
        }
        .onGeometryChange(for: CGFloat.self) { $0.safeAreaInsets.bottom } action: { nuovo in
            sottoVisto = nuovo
            if scelti == nil, !fondoFermo, abs(nuovo - sottoBarra) > 0.5 { sottoBarra = nuovo }
        }
        .onChange(of: interfaccia.daCentrare?.id) { _, _ in centra() }
        .onAppear { centra() }
        .overlay(alignment: .top) {
            if comeIPhone { testaIPhone(linea, per) }
        }
        .overlay(alignment: .topLeading) {
            ZStack(alignment: .topLeading) {
                if !comeIPhone, per < 10, compatta, let etichetta {
                    EtichettaTempo(testo: Testi.tempo(etichetta, per), giu: giu)
                        .padding(.top, 54)
                        .padding(.leading, 12)
                        .transition(.opacity.combined(with: .scale(scale: 0.9, anchor: .topLeading)))
                }
            }
            .animation(Moto.passo, value: !comeIPhone && per < 10 && compatta && etichetta != nil)
            .allowsHitTesting(false)
        }
        .overlay(alignment: .trailing) {
            BarraAnni(linea: linea, rovescio: comeIPhone) { vai($0, linea) }
                .padding(.top, comeIPhone ? altoTesta + 8 : 120)
        }
        .onChange(of: cima) { _, _ in
            timone.inCima()
        }
        .testaCompatta(titolo, visibile: compatta && !comeIPhone, spazioIndietro: torna != nil) { azioni }
        .overlay(alignment: .topLeading) {
            if let torna, !comeIPhone {
                Tondo(simbolo: "chevron.left", etichetta: "Indietro") { torna() }
                    .padding(.leading, 12)
                    .padding(.top, 6)
            }
        }
        .background(Tinta.fondo.ignoresSafeArea())
        .senzaBarraDiSistema()
        .overlay {
            if let anteprima {
                Anteprima(pacchetto: pacchetto, scatto: anteprima)
                    .transition(.opacity.combined(with: .scale(scale: 0.92)))
            }
        }
        .animation(.spring(duration: 0.25), value: anteprima?.id)
        .sensoryFeedback(.impact(weight: .medium), trigger: anteprima?.id) { _, nuovo in nuovo != nil }
        .overlay(alignment: .bottom) {
            ZStack(alignment: .bottom) {
                if let scelti {
                    BarraScelta(quante: scelti.count, tuttiColCuore: tuttiColCuore, raccolta: raccolta,
                                impronte: { impronteScelte }, cuore: { acceso in
                                    let n = impronteScelte.count
                                    if cassetto.cuore(impronteScelte, acceso: acceso) {
                                        annunci.di(acceso ? "Cuore a \(Testi.foto(n))" : "Cuore tolto a \(Testi.foto(n))",
                                                   simbolo: acceso ? "heart.fill" : "heart.slash")
                                        finito()
                                    }
                                }, togli: { chiedeTogli = true }, finito: finito)
                        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { altaScelta = $0 }
                        .padding(.bottom, piedeScelta)
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
            .ignoresSafeArea(.container, edges: .bottom)
        }
        .confirmationDialog("Togliere dalla raccolta?", isPresented: $chiedeTogli, titleVisibility: .visible) {
            Button(impronteScelte.count == 1 ? "Togli 1 foto" : "Togli \(Testi.numero(impronteScelte.count)) foto",
                   role: .destructive) {
                if let raccolta, cassetto.togli(impronteScelte, da: raccolta) {
                    annunci.di("Tolte dalla raccolta", simbolo: "rectangle.stack.badge.minus")
                    finito()
                }
            }
        } message: {
            Text("Le foto restano nell'archivio: escono solo da questa raccolta.")
        }
        .onChange(of: scelti == nil) { _, nessuno in
            interfaccia.scegliendo = !nessuno
            fondoFermo = true
            Task { @MainActor in
                try? await Task.sleep(for: .milliseconds(600))
                guard scelti == nil else { return }
                fondoFermo = false
                if abs(sottoVisto - sottoBarra) > 0.5 { sottoBarra = sottoVisto }
            }
        }
        .onDisappear { if scelti != nil { scelti = nil; interfaccia.scegliendo = false } }
    }

    private var piedeScelta: CGFloat {
        sottoBarra >= altaScelta ? sottoBarra - altaScelta : Gesti.bordi.bottom
    }

    private var comeIPhone: Bool { Griglia.comeIPhone && radice }

    @ViewBuilder
    private var vuotoIPhone: some View {
        if elenco.scatti.isEmpty {
            Vuoto(titolo: "Nessuna foto", testo: vuota)
        }
    }

    private func testaIPhone(_ linea: Linea, _ per: Int) -> some View {
        TestaFoto(titolo: titolo, data: conPeriodo && !elenco.scatti.isEmpty ? Testi.arco(dal, al, per) : nil,
                  conteggio: radice ? nil : sottotitoloVero, nascosto: compatta) {
            azioni
        } sotto: {
            EmptyView()
        }
        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { nuovo in
            if abs(nuovo - altoTesta) > 0.5 { altoTesta = nuovo }
        }
    }

    private func sopra(_ linea: Linea) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Testa(titolo: titolo, sottotitolo: sottotitoloVero, spazioIndietro: torna != nil) { azioni }
            if let testa { testa }
            if elenco.scatti.isEmpty {
                Vuoto(titolo: "Nessuna foto", testo: vuota)
            }
        }
        .environmentObject(cassetto)
        .environmentObject(interfaccia)
        .environmentObject(annunci)
        .environment(\.vaiA, vaiA)
        .environment(\.torna, tornaNellaStrada)
        .tint(Tinta.accento)
    }

    private func azioniGriglia(_ linea: Linea) -> AzioniGriglia {
        AzioniGriglia(
            livello: { livello = $0 },
            compatta: { if compatta != $0 { compatta = $0 } },
            etichetta: { chiave, verso in
                giu = verso
                withAnimation(.spring(duration: 0.38, bounce: 0.16)) { etichetta = chiave }
            },
            altri: { elenco.altri() },
            cambia: { cambia($0) },
            tenuto: { anteprima = $0 },
            apri: { i in
                guard elenco.scatti.indices.contains(i) else { return nil }
                visto = elenco.scatti[i].id
                return AnyView(FotoAperta(pacchetto: pacchetto, elenco: elenco, inizio: i, visto: $visto,
                                          raccolta: raccolta, rovescio: comeIPhone, tutte: radice)
                    .environmentObject(cassetto)
                    .environmentObject(annunci)
                    .environmentObject(interfaccia)
                    .tint(Tinta.accento))
            },
            aperto: { cassetto.aperta = $0 },
            intestazione: { gruppo in
                if gruppo.per == 10 {
                    return AnyView(Intestazione(giorno: gruppo.giorno, luoghi: luoghi(gruppo), quante: quanteDel(gruppo),
                                                tutte: scelti == nil ? nil : tutteDelGiorno(gruppo, linea)))
                }
                return AnyView(IntestazioneBreve(testo: Testi.tempo(gruppo.giorno, gruppo.per), grande: gruppo.per == 4))
            },
            periodo: { a, b in
                if dal != a { dal = a }
                if al != b { al = b }
                if !conPeriodo { conPeriodo = true }
            })
    }

    private var torna: (() -> Void)? {
        if radice || !conIndietro { return nil }
        if let tornaNellaStrada { return tornaNellaStrada }
        return { indietro() }
    }

    private var sottotitoloVero: String? {
        if let sottotitolo { return sottotitolo }
        guard radice else { return nil }
        let n = elenco.totale
        return n == 1 ? "1 foto o video" : "\(Testi.numero(n)) foto e video"
    }

    @ViewBuilder
    private var azioni: some View {
        GruppoDiVetro {
            HStack(spacing: 8) {
                if !elenco.scatti.isEmpty {
                    Button {
                        withAnimation(.snappy) { scelti = scelti == nil ? [] : nil }
                    } label: {
                        Pillola(testo: scelti == nil ? "Scegli" : "Annulla", scelta: scelti != nil, presa: true)
                    }
                    .buttonStyle(Premuto())
                }
                if let menu { menu }
                if radice { AzioniDiTesta(raccolte: true) }
            }
        }
        .tastoDiTesta()
    }

    private func quanteDel(_ gruppo: GruppoDelGiorno) -> Int {
        gruppo.giorno.flatMap { elenco.perGiorno[$0]?.quanti } ?? gruppo.scatti.count
    }

    private var impronteScelte: [String] {
        guard let scelti else { return [] }
        return elenco.scatti.filter { scelti.contains($0.id) }.map(\.impronta)
    }

    private var tuttiColCuore: Bool {
        let i = impronteScelte
        return !i.isEmpty && i.allSatisfy { cassetto.cuori.contains($0) }
    }

    private func finito() {
        withAnimation(.snappy) { scelti = nil }
    }

    private func cambia(_ id: Int64) {
        guard var s = scelti else { return }
        if s.contains(id) { s.remove(id) } else { s.insert(id) }
        scelti = s
    }

    private func tutteDelGiorno(_ gruppo: GruppoDelGiorno, _ linea: Linea) -> (Bool, () -> Void) {
        let ids = Set(gruppo.scatti.map(\.id))
        let completo = gruppo.giorno.flatMap { elenco.perGiorno[$0] }.map { $0.quanti <= ids.count } ?? true
        let tutte = completo && ids.isSubset(of: scelti ?? [])
        return (tutte, {
            guard var s = scelti else { return }
            if tutte {
                s.subtract(ids)
            } else {
                if let g = gruppo.giorno, let i = linea.giorni.firstIndex(of: g) {
                    elenco.almeno(linea.prima[i] + (elenco.perGiorno[g]?.quanti ?? 0))
                }
                for x in elenco.scatti where x.giorno == gruppo.giorno { s.insert(x.id) }
            }
            scelti = s
        })
    }

    private func centra() {
        guard radice, let s = interfaccia.daCentrare else { return }
        interfaccia.daCentrare = nil
        let linea = elenco.linea
        if let g = s.giorno, let i = linea.giorni.firstIndex(of: g) {
            elenco.almeno(linea.prima[i] + (elenco.perGiorno[g]?.quanti ?? 1))
        } else {
            elenco.almeno(elenco.totale)
        }
        timone.centra(s.id)
    }

    private func vai(_ i: Int, _ linea: Linea) {
        guard linea.giorni.indices.contains(i) else { return }
        let giorno = linea.giorni[i]
        elenco.almeno(linea.prima[i] + (elenco.perGiorno[giorno]?.quanti ?? 1))
        timone.vai(giorno)
    }

    private func luoghi(_ gruppo: GruppoDelGiorno) -> [String] {
        if let g = gruppo.giorno, let r = elenco.perGiorno[g] { return r.luoghi }
        var visti: [String: Int] = [:]
        for s in gruppo.scatti { if let l = s.luogo { visti[l, default: 0] += 1 } }
        return visti.sorted { $0.value != $1.value ? $0.value > $1.value : $0.key < $1.key }.map(\.key)
    }
}

struct EtichettaTempo: View {
    let testo: String
    let giu: Bool

    var body: some View {
        ZStack {
            Text(testo)
                .font(Carattere.serif(17, .headline))
                .foregroundStyle(Tinta.ink)
                .monospacedDigit()
                .fixedSize()
                .id(testo)
                .transition(.push(from: giu ? .bottom : .top))
        }
        .padding(.horizontal, 14)
        .frame(height: 34)
        .clipShape(Capsule())
        .vetro(Capsule(), ripiego: .regularMaterial, ombra: true)
    }
}

struct IntestazioneBreve: View {
    let testo: String
    let grande: Bool

    var body: some View {
        Text(testo)
            .font(grande ? Carattere.titoletto : Carattere.giorno)
            .foregroundStyle(Tinta.ink)
            .monospacedDigit()
            .padding(.horizontal, 16)
            .padding(.top, grande ? 16 : 12)
            .padding(.bottom, 6)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct BarraAnni: View {
    let linea: Linea
    var rovescio = false
    let vai: (Int) -> Void
    @State private var dito: CGFloat?
    @State private var ultimo: Int?
    @State private var mese: String?

    var body: some View {
        GeometryReader { g in
            let alto = max(1, g.size.height)
            ZStack(alignment: .topTrailing) {
                Color.clear.contentShape(Rectangle())
                if let dito {
                    let anni = linea.anni
                    ForEach(anni, id: \.anno) { a in
                        Text(a.anno)
                            .font(.system(size: 11, weight: .semibold)).monospacedDigit()
                            .foregroundStyle(Tinta.tenue)
                            .fixedSize()
                            .offset(x: -30, y: min(alto - 14, posto(a, anni) * alto))
                    }
                    if let i = linea.indice(a: frazione(dito / alto)), linea.giorni.indices.contains(i) {
                        Text(Testi.mese(linea.giorni[i]))
                            .font(Carattere.piccolo)
                            .foregroundStyle(Tinta.ink)
                            .fixedSize()
                            .padding(.horizontal, 14).padding(.vertical, 7)
                            .background(Tinta.superficie, in: Capsule())
                            .overlay(Capsule().stroke(Tinta.lineaForte, lineWidth: 0.5))
                            .shadow(color: Tinta.ombra, radius: 10, y: 4)
                            .offset(x: -72, y: min(max(0, dito - 16), alto - 32))
                    }
                    Capsule().fill(Tinta.accento)
                        .frame(width: 5, height: 36)
                        .offset(x: -4, y: min(max(0, dito - 18), alto - 36))
                }
            }
            .gesture(DragGesture(minimumDistance: 0)
                .onChanged { v in
                    guard linea.totale > 0 else { return }
                    dito = min(alto, max(0, v.location.y))
                    if let i = linea.indice(a: frazione(v.location.y / alto)), i != ultimo {
                        ultimo = i
                        mese = String(linea.giorni[i].prefix(7))
                        vai(i)
                    }
                }
                .onEnded { _ in
                    dito = nil
                    ultimo = nil
                    mese = nil
                })
            .sensoryFeedback(.selection, trigger: mese)
        }
        .frame(width: 26)
        .animation(.easeOut(duration: 0.15), value: dito == nil)
    }

    private func frazione(_ f: CGFloat) -> CGFloat {
        rovescio ? 1 - f : f
    }

    private func posto(_ a: Linea.Anno, _ anni: [Linea.Anno]) -> CGFloat {
        guard rovescio, let i = anni.firstIndex(of: a) else { return a.frazione }
        return 1 - (i + 1 < anni.count ? anni[i + 1].frazione : 1)
    }
}

struct TestaFoto<Azioni: View, Sotto: View>: View {
    let titolo: String
    let data: String?
    let conteggio: String?
    let nascosto: Bool
    @ViewBuilder var azioni: () -> Azioni
    @ViewBuilder var sotto: () -> Sotto
    @State private var altoCima: CGFloat = 0
    @State private var altoTutto: CGFloat = 0

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .center, spacing: 8) {
                VStack(alignment: .leading, spacing: 1) {
                    Text(titolo)
                        .font(Carattere.titolo)
                        .foregroundStyle(.white)
                        .shadow(color: .black.opacity(0.35), radius: 3, y: 1)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                        .accessibilityIdentifier("titolo")
                    Text(data ?? " ")
                        .font(Carattere.piccolo.weight(.semibold))
                        .foregroundStyle(.white.opacity(0.94))
                        .shadow(color: .black.opacity(0.4), radius: 2.5, y: 1)
                        .monospacedDigit()
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                        .contentTransition(.numericText())
                        .animation(Moto.passo, value: data)
                        .accessibilityIdentifier("periodo")
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .allowsHitTesting(false)
                azioni()
                    .fixedSize()
                    .layoutPriority(1)
            }
            .padding(.horizontal, 16)
            .padding(.top, 6)
            .padding(.bottom, 8)
            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { altoCima = $0 }
            VStack(alignment: .leading, spacing: 6) {
                if let conteggio {
                    Text(conteggio)
                        .font(Carattere.minore)
                        .foregroundStyle(.white.opacity(0.85))
                        .shadow(color: .black.opacity(0.4), radius: 2.5, y: 1)
                        .lineLimit(1)
                        .padding(.horizontal, 16)
                        .allowsHitTesting(false)
                }
                sotto()
            }
            .opacity(nascosto ? 0 : 1)
            .blur(radius: nascosto ? 6 : 0)
            .offset(y: nascosto ? -10 : 0)
            .allowsHitTesting(!nascosto)
            .accessibilityHidden(nascosto)
        }
        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { altoTutto = $0 }
        .background(alignment: .top) {
            SfumaturaScura(sotto: nascosto ? 40 - max(0, altoTutto - altoCima) : 40)
        }
        .animation(Moto.scena, value: nascosto)
    }
}

struct Intestazione: View {
    let giorno: String?
    let luoghi: [String]
    var quante: Int? = nil
    var tutte: (Bool, () -> Void)? = nil

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            VStack(alignment: .leading, spacing: 1) {
                Text(Testi.giorno(giorno)).font(Carattere.giorno).foregroundStyle(Tinta.ink)
                if let l = Testi.luoghi(luoghi) {
                    Text(l).font(Carattere.minore).foregroundStyle(Tinta.tenue).lineLimit(1)
                }
            }
            Spacer(minLength: 8)
            if let tutte {
                Button(tutte.0 ? "Nessuna" : "Tutte", action: tutte.1)
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(Tinta.accento)
            } else if let quante {
                Text(Testi.foto(quante)).font(.system(size: 12)).foregroundStyle(Tinta.tenue).monospacedDigit()
            }
        }
        .padding(.horizontal, 16)
        .padding(.top, 18)
        .padding(.bottom, 8)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct Luccichio: View {
    @State private var acceso = false

    var body: some View {
        Rectangle()
            .fill(acceso ? Tinta.superficieAlta : Tinta.pozzo)
            .onAppear { withAnimation(.easeInOut(duration: 0.9).repeatForever()) { acceso = true } }
    }
}

struct Anteprima: View {
    let pacchetto: Pacchetto
    let scatto: Scatto
    @State private var immagine: UIImage?
    @State private var originale = false
    @StateObject private var movimento = Movimento()

    var body: some View {
        ZStack {
            Rectangle().fill(.ultraThinMaterial).ignoresSafeArea()
            if let immagine {
                Image(uiImage: immagine)
                    .resizable()
                    .allowedDynamicRange(originale ? .high : .standard)
                    .scaledToFit()
                    .overlay {
                        if scatto.live || scatto.video {
                            StratoVideo(lettore: movimento.lettore)
                                .opacity(movimento.inCorso ? 1 : 0)
                        }
                    }
                    .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                    .shadow(color: .black.opacity(0.35), radius: 24, y: 10)
                    .padding(24)
            }
        }
        .allowsHitTesting(false)
        .onDisappear { movimento.chiudi() }
        .task(id: scatto.id) {
            let mini = scatto.mini ?? scatto.posto
            immagine = Miniature.tutte.pronta(mini)
            if scatto.video {
                if immagine == nil { immagine = await Miniature.tutte.carica(pacchetto, mini, lato: 600) }
                await movimento.prepara(pacchetto: pacchetto, posto: scatto.posto)
            } else {
                if let grande = await Originali.tutti.carica(pacchetto, scatto.posto) {
                    immagine = grande
                    originale = true
                } else if immagine == nil {
                    immagine = await Miniature.tutte.carica(pacchetto, mini, lato: 600)
                }
                if scatto.live, let m = scatto.postoMovimento {
                    await movimento.prepara(pacchetto: pacchetto, posto: m)
                }
            }
            if !Task.isCancelled, movimento.pronto { movimento.inAnello() }
        }
    }
}

struct VoceImpostazione: View {
    let nome: String
    let valore: String

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Text(nome).font(.system(size: 15)).foregroundStyle(Tinta.tenue)
            Spacer(minLength: 8)
            Text(valore).font(.system(size: 15, weight: .medium)).foregroundStyle(Tinta.ink)
                .multilineTextAlignment(.trailing)
        }
        .padding(.vertical, 11)
    }
}

struct GruppoImpostazioni<Dentro: View>: View {
    let titolo: String
    var nota: String? = nil
    @ViewBuilder var dentro: () -> Dentro

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(titolo.uppercased()).etichettaMaiuscola().padding(.horizontal, 4)
            VStack(alignment: .leading, spacing: 0) { dentro() }
                .padding(.horizontal, 14)
                .padding(.vertical, 4)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Tinta.fondo, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(Tinta.linea, lineWidth: 0.5))
            if let nota {
                Text(nota).font(.system(size: 12.5)).foregroundStyle(Tinta.tenue).padding(.horizontal, 4)
            }
        }
    }
}

struct Spiegazione: View {
    let testo: String

    var body: some View {
        Text(testo).font(.system(size: 14.5)).foregroundStyle(Tinta.attenuato)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.vertical, 11)
    }
}

struct QualiImpostazioni: Hashable {
    var argomento: ArgomentoImpostazioni? = nil
}

enum ArgomentoImpostazioni: String, Hashable, CaseIterable {
    case firma, blocco, riservatezza, griglia, foto, caso, licenze

    var titolo: String {
        switch self {
        case .firma: "Firma"
        case .blocco: "Blocco"
        case .riservatezza: "Riservatezza"
        case .griglia: "Griglia"
        case .foto: "Foto aperta"
        case .caso: "A caso"
        case .licenze: "Licenze"
        }
    }

    var simbolo: String {
        switch self {
        case .firma: "signature"
        case .blocco: "lock"
        case .riservatezza: "eye.slash"
        case .griglia: "arrow.up.left.and.arrow.down.right"
        case .foto: "hand.tap"
        case .caso: "shuffle"
        case .licenze: "doc.text"
        }
    }

    var sotto: String {
        switch self {
        case .firma: "Si rinnova con AltStore"
        case .blocco: "Face ID al rientro, password ogni 7 giorni"
        case .riservatezza: "Niente internet, un solo permesso"
        case .griglia: "Più foto o più grandi, col pizzico"
        case .foto: "Tocchi e gesti"
        case .caso: "La mostra, tocco per tocco"
        case .licenze: "SQLite, CryptoKit, Source Serif 4"
        }
    }

    var fatti: [(String, String, String?)] {
        switch self {
        case .firma: [
            ("arrow.clockwise", "Si rinnova con AltStore", "Avvia AltServer sul fisso o sul portatile"),
            ("checkmark", "Rinnovare non tocca niente", "Il pacchetto resta com'è"),
            ("exclamationmark.triangle", "Non cancellare l'app", "Porterebbe via il pacchetto: andrebbe ricopiato tutto dal PC"),
        ]
        case .blocco: [
            ("rectangle.portrait.and.arrow.right", "Si chiude da solo", "Appena esci o cambi app"),
            ("faceid", "Al rientro chiede Face ID", "Ogni volta che torni nel Visore"),
            ("key", "La password torna ogni 7 giorni", "E dopo un riavvio o 5 Face ID falliti"),
        ]
        case .riservatezza: [
            ("record.circle", "Si copre se registri lo schermo", "Anche se lo duplichi su un altro schermo"),
            ("camera.viewfinder", "Negli screenshot esce nero", nil),
            ("camera", "È una difesa parziale", "Una seconda fotocamera la supera"),
            ("wifi.slash", "Niente internet", "Niente notifiche, niente tastiere di altre app"),
            ("location", "Un solo permesso", "La posizione mentre è aperto, per il diario"),
        ]
        case .griglia: [
            ("arrow.up.left.and.arrow.down.right", "Pizzica la griglia", "1, 3, 5, 15 o 31 foto per riga"),
            ("calendar", "A 15 per riga", "In cima la data mostra i mesi"),
            ("calendar", "A 31 per riga", "In cima la data mostra gli anni"),
        ]
        case .foto: [
            ("hand.tap", "Un tocco", "Nasconde e rimostra tutto"),
            ("hand.point.up", "Tieni premuto su una live photo", "Si muove finché tieni"),
            ("heart", "Due tocchi", "Mettono il cuore"),
            ("rectangle.split.3x1", "Le miniature in basso", "Toccane una per saltarci"),
            ("arrow.down", "Giù di scatto", "Chiude la foto"),
            ("arrow.up", "Su", "Mostra le informazioni"),
        ]
        case .caso: [
            ("shuffle", "Il tasto arancio con le frecce", "Accanto all'ingranaggio: mescola foto, Live e video"),
            ("checklist", "Scegli, poi guarda", "Tipo, nodi, persone e anni"),
            ("arrow.left.and.right", "Tocca a destra o a sinistra", "Avanti o indietro"),
            ("hand.tap", "Tocca al centro", "Nasconde i comandi"),
            ("pause", "Tieni premuto", "Ferma la mostra"),
            ("heart", "Due tocchi", "Mettono il cuore"),
            ("arrow.down", "Giù", "Chiude"),
        ]
        case .licenze: [
            ("cylinder", "SQLite", "Pubblico dominio"),
            ("lock.shield", "CryptoKit", "Di Apple, compresa nel sistema"),
            ("textformat", "Source Serif 4", "SIL Open Font License"),
            ("chevron.left.forwardslash.chevron.right", "Il resto del Visore", "Scritto per questo progetto, senza librerie di altri"),
        ]
        }
    }
}

enum StatoFirma {
    static func giorni() -> Int? {
        guard let scade = Firma.scadenza() else { return nil }
        return scade <= Date() ? -1 : Firma.giorni(fino: scade)
    }

    static func breve() -> String? {
        guard let g = giorni() else { return nil }
        switch g {
        case ..<0: return "scaduta"
        case 0: return "oggi"
        case 1: return "domani"
        default: return "\(g) giorni"
        }
    }

    static func avviso() -> Color? {
        guard let g = giorni(), g <= 2 else { return nil }
        return g <= 0 ? Tinta.male : Tinta.attenzione
    }

    static func testa() -> String {
        guard let g = giorni() else { return "Come si vede e come si protegge il Visore" }
        switch g {
        case ..<0: return "La firma è scaduta: rinnovala con AltStore"
        case 0: return "La firma scade oggi: rinnovala con AltStore"
        case 1: return "La firma scade domani"
        default: return "Firma valida ancora \(g) giorni"
        }
    }
}

struct IconaImpostazione: View {
    let simbolo: String
    var tinta: Color = Tinta.accento
    var piena = false

    var body: some View {
        Image(systemName: simbolo)
            .font(.system(size: 15, weight: .medium))
            .foregroundStyle(piena ? Color.white : tinta)
            .frame(width: 34, height: 34)
            .background(piena ? AnyShapeStyle(Tinta.arancio) : AnyShapeStyle(tinta.opacity(0.16)),
                        in: piena ? AnyShape(Circle()) : AnyShape(RoundedRectangle(cornerRadius: 9, style: .continuous)))
            .accessibilityHidden(true)
    }
}

struct RigaImpostazione: View {
    let simbolo: String
    let titolo: String
    var sotto: String? = nil
    var valore: String? = nil
    var tinta: Color = Tinta.accento
    var tintaValore: Color = Tinta.tenue
    var forte = false
    var piena = false
    var freccia = true

    var body: some View {
        HStack(spacing: 12) {
            IconaImpostazione(simbolo: simbolo, tinta: tinta, piena: piena)
            VStack(alignment: .leading, spacing: 2) {
                Text(titolo)
                    .font(.system(size: 15.5, weight: .medium))
                    .foregroundStyle(Tinta.ink)
                    .fixedSize(horizontal: false, vertical: true)
                if let sotto {
                    Text(sotto).font(.system(size: 12.5)).foregroundStyle(Tinta.tenue)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .layoutPriority(1)
            if let valore {
                Text(valore)
                    .font(.system(size: 13.5, weight: forte ? .semibold : .regular))
                    .foregroundStyle(tintaValore)
                    .monospacedDigit()
                    .lineLimit(1)
                    .fixedSize()
            }
            if freccia { Freccia() }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .frame(minHeight: 60)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}

struct InterruttoreImpostazione: View {
    let simbolo: String
    let titolo: String
    let sotto: String
    let acceso: Bool
    var manca = false
    let cambia: () -> Void

    var body: some View {
        Button(action: cambia) {
            HStack(spacing: 12) {
                IconaImpostazione(simbolo: simbolo)
                VStack(alignment: .leading, spacing: 2) {
                    Text(titolo).font(.system(size: 15.5, weight: .medium)).foregroundStyle(Tinta.ink)
                    Text(sotto).font(.system(size: 12.5)).foregroundStyle(Tinta.tenue)
                        .fixedSize(horizontal: false, vertical: true)
                        .contentTransition(.opacity)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                Toggle("", isOn: .constant(acceso))
                    .labelsHidden()
                    .tint(Tinta.bene)
                    .allowsHitTesting(false)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .frame(minHeight: 60)
            .contentShape(Rectangle())
            .opacity(manca ? 0.55 : 1)
        }
        .buttonStyle(Premibile())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(titolo)
        .accessibilityValue(acceso ? "Acceso" : "Spento")
        .accessibilityHint(sotto)
        .accessibilityAddTraits(.isToggle)
    }
}

struct ImpostazioniVista: View {
    let pacchetto: Pacchetto
    var quali = QualiImpostazioni()
    @EnvironmentObject var cassetto: Cassetto
    @Environment(\.dismiss) private var chiudi
    @Environment(\.torna) private var torna
    @Environment(\.accessibilityReduceMotion) private var piano
    @AppStorage("visore.proporzioni") private var proporzioni = false
    @AppStorage(Giro.chiave) private var giroVisto = false
    @AppStorage(Vetro.chiave) private var vetro = true
    @StateObject private var avvisi = Annunci()
    @State private var quanti = 0
    @State private var tremaVetro = 0
    @State private var copiate = 0
    @State private var apparso = false
    @State private var compatta = false

    private var titolo: String { quali.argomento?.titolo ?? "Impostazioni" }

    private func indietro() {
        if let torna { torna() } else { chiudi() }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                Testa(titolo: titolo, sottotitolo: sottotitolo, indietro: { indietro() }) { EmptyView() }
                    .padding(.horizontal, -16)
                if let a = quali.argomento { argomento(a) } else { radice }
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 100)
            .frame(maxWidth: 720)
            .frame(maxWidth: .infinity)
        }
        .scrollIndicators(.hidden)
        .segueLaTesta($compatta)
        .testaCompatta(titolo, visibile: compatta, indietro: { indietro() }) { EmptyView() }
        .background(Tinta.fondo.ignoresSafeArea())
        .senzaBarraDiSistema()
        .modifier(ConAnnunci(annunci: avvisi, sopra: 100))
        .sensoryFeedback(.selection, trigger: vetro)
        .sensoryFeedback(.selection, trigger: proporzioni)
        .sensoryFeedback(.warning, trigger: tremaVetro)
        .sensoryFeedback(.success, trigger: copiate)
        .task {
            if quali.argomento == nil { quanti = (try? pacchetto.archivio.quanti()) ?? 0 }
            apparso = true
        }
    }

    private var sottotitolo: String {
        switch quali.argomento {
        case nil, .firma?: StatoFirma.testa()
        case let a?: a.sotto
        }
    }

    private func titoletto(_ testo: String, _ nota: String? = nil, _ i: Int) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text(testo.uppercased()).etichettaMaiuscola()
            Spacer(minLength: 8)
            if let nota { Text(nota).font(.system(size: 12)).foregroundStyle(Tinta.tenue) }
        }
        .padding(.horizontal, 4)
        .padding(.top, 22)
        .padding(.bottom, 8)
        .entra(apparso, i, piano)
    }

    private var notaVetro: String {
        if !Vetro.vero(true) {
            return UIAccessibility.isReduceTransparencyEnabled ? "Spento da «Riduci trasparenza»" : "Arriva con iOS 26"
        }
        return vetro ? "Tasti e barre di vetro" : "Tasti pieni e barre opache"
    }

    private var diarioSotto: String {
        guard let dal = cassetto.diarioDal else { return "Ancora vuoto" }
        return "Dal \(Testi.giorno(String(dal.prefix(10))))"
    }

    private var versioneVisore: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? ""
    }

    private func vai(_ a: ArgomentoImpostazioni) -> some View {
        NavigationLink(value: QualiImpostazioni(argomento: a)) {
            RigaImpostazione(simbolo: a.simbolo, titolo: a.titolo, sotto: a.sotto)
        }
        .buttonStyle(Premibile())
    }

    @ViewBuilder
    private var radice: some View {
        let info = pacchetto.archivio.informazioni()
        titoletto("Aspetto", nil, 0)
        Scheda {
            InterruttoreImpostazione(simbolo: "drop.halffull", titolo: "Vetro liquido", sotto: notaVetro,
                                     acceso: vetro && Vetro.vero(true), manca: !Vetro.vero(true)) { cambiaVetro() }
            Separa(rientro: 60)
            InterruttoreImpostazione(simbolo: "rectangle.grid.3x2", titolo: "Proporzioni vere",
                                     sotto: proporzioni ? "Ogni foto con la sua forma" : "Miniature quadrate, piene",
                                     acceso: proporzioni) { withAnimation(Moto.passo) { proporzioni.toggle() } }
        }
        .modifier(Trema(volte: tremaVetro))
        .entra(apparso, 1, piano)
        titoletto("Protezione", nil, 2)
        Scheda {
            NavigationLink(value: QualiImpostazioni(argomento: .firma)) {
                RigaImpostazione(simbolo: "signature", titolo: "Firma", sotto: "Si rinnova con AltStore",
                                 valore: StatoFirma.breve(), tinta: StatoFirma.avviso() ?? Tinta.accento,
                                 tintaValore: StatoFirma.avviso() ?? Tinta.tenue, forte: StatoFirma.avviso() != nil)
            }
            .buttonStyle(Premibile())
            Separa(rientro: 60)
            vai(.blocco)
            Separa(rientro: 60)
            NavigationLink(value: QualiImpostazioni(argomento: .riservatezza)) {
                RigaImpostazione(simbolo: "eye.slash", titolo: "Riservatezza", sotto: "Diario \(diarioSotto.lowercased())")
            }
            .buttonStyle(Premibile())
        }
        .entra(apparso, 3, piano)
        titoletto("Come si usa", nil, 4)
        Scheda {
            vai(.griglia)
            Separa(rientro: 60)
            NavigationLink(value: QualiImpostazioni(argomento: .foto)) {
                RigaImpostazione(simbolo: "hand.tap", titolo: "Foto aperta", sotto: "Tocchi e gesti",
                                 valore: "\(ArgomentoImpostazioni.foto.fatti.count)")
            }
            .buttonStyle(Premibile())
            Separa(rientro: 60)
            NavigationLink(value: QualiImpostazioni(argomento: .caso)) {
                RigaImpostazione(simbolo: "shuffle", titolo: "A caso", sotto: ArgomentoImpostazioni.caso.sotto,
                                 valore: "\(ArgomentoImpostazioni.caso.fatti.count)", piena: true)
            }
            .buttonStyle(Premibile())
            Separa(rientro: 60)
            Button {
                giroVisto = false
                indietro()
            } label: {
                RigaImpostazione(simbolo: "sparkles", titolo: "Rivedi il giro di benvenuto", sotto: "\(Giro.passi.count) pagine, dall'inizio")
            }
            .buttonStyle(Premibile())
        }
        .entra(apparso, 5, piano)
        titoletto("Pacchetto", "ultima copia dal PC", 6)
        Numeri(voci: numeriPacchetto(info))
            .entra(apparso, 7, piano)
        Scheda {
            RigaImpostazione(simbolo: "shippingbox", titolo: "Versioni",
                             sotto: ["Visore \(versioneVisore)", info["versione_officina"].map { "Officina \($0)" }]
                                .compactMap { $0 }.joined(separator: " · "),
                             freccia: false)
            Separa(rientro: 60)
            Button {
                let (testo, quante) = MisuraVideo.daIncollare()
                guard quante > 0 else { return }
                UIPasteboard.general.setItems([[UTType.utf8PlainText.identifier: testo]], options: [
                    .localOnly: true,
                    .expirationDate: Date().addingTimeInterval(MisuraVideo.negliAppunti),
                ])
                copiate += 1
                avvisi.di(quante == 1 ? "Copiata la misura" : "Copiate le ultime \(quante) misure", simbolo: "doc.on.doc")
            } label: {
                RigaImpostazione(simbolo: "film", titolo: "Ultimo video aperto",
                                 sotto: MisuraVideo.ultima?.aParole ?? "Ancora nessuno",
                                 valore: MisuraVideo.ultima == nil ? nil : "Copia", tintaValore: Tinta.accento,
                                 freccia: false)
            }
            .buttonStyle(Premibile())
            Separa(rientro: 60)
            vai(.licenze)
        }
        .padding(.top, 12)
        .entra(apparso, 8, piano)
    }

    private func numeriPacchetto(_ info: [String: String]) -> [(String, String)] {
        var voci: [(String, String)] = [(Testi.numero(quanti), quanti == 1 ? "scatto" : "scatti")]
        if let n = info["nuove_ultimo_travaso"].flatMap(Int.init) { voci.append((Testi.numero(n), n == 1 ? "nuova" : "nuove")) }
        if let fatto = info["fatto_il"], let q = quando(fatto) { voci.append(q) }
        return voci
    }

    private func quando(_ testo: String) -> (String, String)? {
        guard let data = ISO8601DateFormatter().date(from: testo) else { return nil }
        let it = Locale(identifier: "it_IT")
        return (data.formatted(.dateTime.day().month(.abbreviated).locale(it)),
                "alle " + data.formatted(.dateTime.hour(.twoDigits(amPM: .omitted)).minute().locale(it)))
    }

    @ViewBuilder
    private func argomento(_ a: ArgomentoImpostazioni) -> some View {
        if a == .firma, let breve = StatoFirma.breve() {
            Numeri(voci: [(breve, (StatoFirma.giorni() ?? 0) > 1 ? "alla scadenza" : "scade la firma"), ("AltStore", "per rinnovarla")])
                .padding(.top, 6)
                .entra(apparso, 0, piano)
        }
        Scheda {
            ForEach(Array(a.fatti.enumerated()), id: \.offset) { i, f in
                if i > 0 { Separa(rientro: 60) }
                RigaImpostazione(simbolo: f.0, titolo: f.1, sotto: f.2,
                                 tinta: f.0 == "exclamationmark.triangle" ? Tinta.attenzione : Tinta.accento,
                                 piena: a == .caso && i == 0, freccia: false)
            }
        }
        .padding(.top, 12)
        .entra(apparso, 1, piano)
        if a == .riservatezza {
            titoletto("Diario", nil, 2)
            Scheda {
                RigaImpostazione(simbolo: "book.closed", titolo: "Diario", sotto: diarioSotto, freccia: false)
            }
            .entra(apparso, 3, piano)
            Text("Ogni volta che apri il Visore: quando, per quanto, dove e quante foto. Resta sull'iPhone.")
                .font(.system(size: 12.5)).foregroundStyle(Tinta.tenue)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 4).padding(.top, 8)
                .entra(apparso, 4, piano)
        }
    }

    private func cambiaVetro() {
        guard Vetro.vero(true) else {
            tremaVetro += 1
            avvisi.di(UIAccessibility.isReduceTransparencyEnabled ? "Spento da «Riduci trasparenza»" : "Serve iOS 26",
                      simbolo: "exclamationmark.circle")
            return
        }
        withAnimation(Moto.scena) { vetro.toggle() }
    }
}

struct BarraScelta: View {
    let quante: Int
    let tuttiColCuore: Bool
    let raccolta: Int64?
    let impronte: () -> [String]
    let cuore: (Bool) -> Void
    let togli: () -> Void
    let finito: () -> Void

    var body: some View {
        HStack(spacing: 6) {
            Button { cuore(!tuttiColCuore) } label: {
                Image(systemName: tuttiColCuore ? "heart.slash" : "heart")
                    .font(.system(size: 18)).frame(width: 44, height: 44).contentShape(Circle())
            }
            .buttonStyle(Premuto(quanto: 0.88))
            .accessibilityLabel(tuttiColCuore ? "Togli il cuore" : "Metti il cuore")
            Text(quante == 0 ? "Tocca le foto" : quante == 1 ? "1 scelta" : "\(Testi.numero(quante)) scelte")
                .font(.system(size: 14, weight: .semibold)).monospacedDigit()
                .contentTransition(.numericText())
                .frame(minWidth: 110)
            if raccolta != nil {
                Button(role: .destructive, action: togli) {
                    Image(systemName: "rectangle.stack.badge.minus")
                        .font(.system(size: 17)).frame(width: 44, height: 44).contentShape(Circle())
                }
                .buttonStyle(Premuto(quanto: 0.88))
                .accessibilityLabel("Togli dalla raccolta")
            }
            MenuRaccolta(impronte: impronte, fatto: finito) {
                Image(systemName: "rectangle.stack.badge.plus")
                    .font(.system(size: 17)).frame(width: 44, height: 44).contentShape(Circle())
            }
            .accessibilityLabel("Aggiungi a una raccolta")
        }
        .foregroundStyle(Tinta.ink)
        .disabled(quante == 0)
        .padding(5)
        .vetro(Capsule(), interattivo: true, ripiego: .regularMaterial, ombra: true)
        .animation(Moto.passo, value: quante)
        .padding(.bottom, 6)
        .frame(maxWidth: .infinity)
    }
}
