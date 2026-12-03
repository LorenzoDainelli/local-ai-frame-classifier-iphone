import AVFoundation
import Foundation
import UniformTypeIdentifiers

public final class VideoCifrato: NSObject, AVAssetResourceLoaderDelegate {

    public static let schema = "visore-cifrato"
    private static let pezzo = 1024 * 1024

    public let lettore: LettoreCifrato
    public let asset: AVURLAsset
    private let coda = DispatchQueue(label: "visore.video", qos: .userInitiated)
    private let tipo: String

    public convenience init(pacchetto: Pacchetto, posto: String) throws {
        try self.init(lettore: pacchetto.lettore(posto))
    }

    public init(lettore: LettoreCifrato) {
        self.lettore = lettore
        let testa = (try? lettore.leggi(da: 0, quanti: 12)) ?? Data()
        let marca = testa.count >= 12 ? String(decoding: testa[testa.startIndex + 8..<testa.startIndex + 12], as: UTF8.self) : ""
        tipo = marca == "qt  " ? UTType.quickTimeMovie.identifier : UTType.mpeg4Movie.identifier
        asset = AVURLAsset(url: URL(string: "\(VideoCifrato.schema)://\(UUID().uuidString)")!)
        super.init()
        asset.resourceLoader.setDelegate(self, queue: coda)
    }

    public static let volte = 8.0
    public static let davanti = 8.0
    public static let scorta = 1.0

    private struct Attesa {
        let richiesta: AVAssetResourceLoadingRequest
        let via: CFAbsoluteTime
        var dati = 0
    }

    private var attese: [Attesa] = []
    private var turno = 0
    private var alLavoro = false
    private var sveglia = 0
    private var consegnato = 0
    private var occupato: Double = 0
    private var richieste = 0
    private var annullate = 0
    private var ridato = 0
    private var giaDati = IndexSet()
    private var ultimaRichiesta: CFAbsoluteTime?
    private var ultimoAnnullo: CFAbsoluteTime?
    private var dopoAnnullo: [Double] = []
    private var fineFile = 0
    private var limitate = 0
    private var chiesti = 0
    private var ritmo: Double?
    private var gettoni: Double = 0
    private var ultimoGettone: CFAbsoluteTime = 0

    func consegnati() -> Int { coda.sync { consegnato } }

    public struct Consegna: Equatable, Sendable {
        public let byte: Int
        public let secondi: Double
        public let richieste: Int
        public let annullate: Int
        public let ridati: Int
        public let dopoAnnullo: [Double]
        public let fineFile: Int
        public let limitate: Int
        public let chiesti: Int
    }

    public func consegna() -> Consegna {
        coda.sync {
            Consegna(byte: consegnato, secondi: occupato, richieste: richieste, annullate: annullate, ridati: ridato,
                     dopoAnnullo: dopoAnnullo, fineFile: fineFile, limitate: limitate, chiesti: chiesti)
        }
    }

    public func aperte() -> (quante: Int, dallUltima: Double?) {
        coda.sync {
            let vive = attese.filter { !$0.richiesta.isCancelled && !$0.richiesta.isFinished }.count
            return (vive, ultimaRichiesta.map { CFAbsoluteTimeGetCurrent() - $0 })
        }
    }

    public func dosa(byteAlSecondo: Double) {
        guard byteAlSecondo.isFinite, byteAlSecondo > 0 else { return }
        coda.async { [weak self] in
            guard let self else { return }
            self.ritmo = byteAlSecondo
            self.gettoni = VideoCifrato.capienza(ritmo: byteAlSecondo)
            self.ultimoGettone = CFAbsoluteTimeGetCurrent()
        }
    }

    public static func capienza(ritmo: Double) -> Double {
        max(Double(pezzo), ritmo * scorta)
    }

    public static func attesa(ritmo: Double, gettoni: Double, dati: Int, tempo: Double, quanti: Int) -> Double {
        let serve = Double(quanti)
        let perGettoni = (serve - gettoni) / (ritmo * volte)
        let limite = max(Double(pezzo), ritmo * (davanti + 2 * tempo))
        let voluti = Double(dati) + serve
        let perDavanti = voluti <= limite ? 0 : (voluti - ritmo * (davanti + 2 * tempo)) / (2 * ritmo)
        return max(perGettoni, perDavanti, 0)
    }

    public func resourceLoader(_ resourceLoader: AVAssetResourceLoader,
                        shouldWaitForLoadingOfRequestedResource richiesta: AVAssetResourceLoadingRequest) -> Bool {
        if let info = richiesta.contentInformationRequest {
            info.contentType = tipo
            info.contentLength = Int64(lettore.dimensione)
            info.isByteRangeAccessSupported = true
        }
        guard let dati = richiesta.dataRequest else {
            richiesta.finishLoading()
            return true
        }
        let ora = CFAbsoluteTimeGetCurrent()
        if dati.requestsAllDataToEndOfResource {
            fineFile += 1
        } else {
            limitate += 1
            chiesti += dati.requestedLength
        }
        if let annullo = ultimoAnnullo {
            dopoAnnullo.append(ora - annullo)
            ultimoAnnullo = nil
        }
        attese.append(Attesa(richiesta: richiesta, via: ora))
        richieste += 1
        ultimaRichiesta = ora
        if !alLavoro {
            alLavoro = true
            sveglia += 1
            coda.async { [weak self] in self?.unPasso() }
        }
        return true
    }

    public func resourceLoader(_ resourceLoader: AVAssetResourceLoader,
                        didCancel richiesta: AVAssetResourceLoadingRequest) {
        annullate += 1
        ultimoAnnullo = CFAbsoluteTimeGetCurrent()
        attese.removeAll { $0.richiesta === richiesta }
    }

    private func tratto(_ dati: AVAssetResourceLoadingDataRequest) -> (dove: Int, fine: Int) {
        let fine = dati.requestsAllDataToEndOfResource
            ? lettore.dimensione
            : min(lettore.dimensione, Int(dati.requestedOffset) + dati.requestedLength)
        return (max(Int(dati.currentOffset), Int(dati.requestedOffset)), fine)
    }

    private func scegli(ora: CFAbsoluteTime) -> (quale: Int?, attendi: Double) {
        if let ritmo {
            let capienza = VideoCifrato.capienza(ritmo: ritmo)
            gettoni = min(capienza, gettoni + (ora - ultimoGettone) * ritmo * VideoCifrato.volte)
        }
        ultimoGettone = ora
        var attendi = Double.infinity
        for k in 1...attese.count {
            let i = (turno + k) % attese.count
            let a = attese[i]
            guard let ritmo, let dati = a.richiesta.dataRequest else { return (i, 0) }
            let (dove, fine) = tratto(dati)
            let quanti = min(fine, (dove / VideoCifrato.pezzo + 1) * VideoCifrato.pezzo) - dove
            if quanti <= 0 { return (i, 0) }
            let tra = VideoCifrato.attesa(ritmo: ritmo, gettoni: gettoni, dati: a.dati, tempo: ora - a.via, quanti: quanti)
            if tra <= 0 { return (i, 0) }
            attendi = min(attendi, tra)
        }
        return (nil, attendi)
    }

    private func unPasso() {
        attese.removeAll { $0.richiesta.isCancelled || $0.richiesta.isFinished }
        guard !attese.isEmpty else {
            alLavoro = false
            return
        }
        let (quale, attendi) = scegli(ora: CFAbsoluteTimeGetCurrent())
        guard let quale else {
            alLavoro = false
            sveglia += 1
            let questa = sveglia
            coda.asyncAfter(deadline: .now() + max(attendi, 0.002)) { [weak self] in
                guard let self, self.sveglia == questa, !self.alLavoro else { return }
                self.alLavoro = true
                self.unPasso()
            }
            return
        }
        turno = quale
        let richiesta = attese[quale].richiesta
        guard let dati = richiesta.dataRequest else {
            attese.remove(at: quale)
            richiesta.finishLoading()
            coda.async { [weak self] in self?.unPasso() }
            return
        }
        let (dove, fine) = tratto(dati)
        if dove >= fine {
            attese.remove(at: quale)
            richiesta.finishLoading()
        } else {
            let via = CFAbsoluteTimeGetCurrent()
            defer { occupato += CFAbsoluteTimeGetCurrent() - via }
            do {
                let finoA = min(fine, (dove / VideoCifrato.pezzo + 1) * VideoCifrato.pezzo)
                let pezzo = try lettore.leggi(da: dove, quanti: finoA - dove)
                if pezzo.isEmpty {
                    attese.remove(at: quale)
                    richiesta.finishLoading()
                } else {
                    dati.respond(with: pezzo)
                    consegnato += pezzo.count
                    attese[quale].dati += pezzo.count
                    if ritmo != nil { gettoni -= Double(pezzo.count) }
                    let tratto = dove..<(dove + pezzo.count)
                    ridato += giaDati.intersection(IndexSet(integersIn: tratto)).count
                    giaDati.insert(integersIn: tratto)
                }
            } catch {
                attese.remove(at: quale)
                richiesta.finishLoading(with: error)
            }
        }
        coda.async { [weak self] in self?.unPasso() }
    }
}
