import AVFoundation
import SwiftUI
import UIKit
import VisoreKit

@MainActor
enum Suono {
    enum Modo: Int { case muto, suona }

    static var scelta: Bool? {
        didSet { decidi(poi: nil) }
    }
    private static var chi: Set<ObjectIdentifier> = []
    private static var vanno: Set<ObjectIdentifier> = []
    private static var attuale: Modo?
    private static var giro = 0
    private static let coda = DispatchQueue(label: "visore.suono", qos: .userInitiated)

    static func avvio() { decidi(poi: nil) }

    static func cambierebbe(suona: Bool) -> Bool {
        guard suona else { return false }
        return Modo.suona.rawValue > (attuale?.rawValue ?? -1)
    }

    static func metti(_ quale: AnyObject, suona: Bool, poi: (@MainActor @Sendable () -> Void)? = nil) {
        let id = ObjectIdentifier(quale)
        vanno.insert(id)
        if suona { chi.insert(id) } else { chi.remove(id) }
        decidi(poi: poi)
    }

    static func basta(_ quale: AnyObject) {
        let id = ObjectIdentifier(quale)
        vanno.remove(id)
        chi.remove(id)
        decidi(poi: nil)
    }

    private static func decidi(poi: (@MainActor @Sendable () -> Void)?) {
        let voluto: Modo = chi.isEmpty ? .muto : .suona
        giro += 1
        let questo = giro
        if voluto == attuale {
            poi?()
            return
        }
        if voluto.rawValue > (attuale?.rawValue ?? -1) {
            applica(voluto, poi: poi)
            return
        }
        poi?()
        guard vanno.isEmpty else { return }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) {
            MainActor.assumeIsolated {
                guard questo == giro, vanno.isEmpty else { return }
                let ora: Modo = chi.isEmpty ? .muto : .suona
                if ora != attuale { applica(ora, poi: nil) }
            }
        }
    }

    private static func applica(_ voluto: Modo, poi: (@MainActor @Sendable () -> Void)?) {
        attuale = voluto
        coda.async {
            let sessione = AVAudioSession.sharedInstance()
            switch voluto {
            case .muto:
                try? sessione.setCategory(.ambient, mode: .default, options: [.mixWithOthers])
            case .suona:
                try? sessione.setCategory(.playback, mode: .moviePlayback)
            }
            try? sessione.setActive(true)
            guard let poi else { return }
            DispatchQueue.main.async { MainActor.assumeIsolated { poi() } }
        }
    }
}

@MainActor
enum Chiari {
    private final class Debole {
        weak var video: VideoInChiaro?
        init(_ video: VideoInChiaro) { self.video = video }
    }

    private static var vivi: [String: Debole] = [:]
    private static var inCorso: [String: Task<VideoInChiaro?, Never>] = [:]

    static func prendi(_ pacchetto: Pacchetto, _ posto: String) async -> VideoInChiaro? {
        let chiave = pacchetto.cartella.path + "|" + posto
        if let video = vivi[chiave]?.video { return video }
        if let lavoro = inCorso[chiave] { return await lavoro.value }
        let lavoro = Task.detached(priority: .userInitiated) { try? VideoInChiaro(pacchetto: pacchetto, posto: posto) }
        inCorso[chiave] = lavoro
        let video = await lavoro.value
        inCorso[chiave] = nil
        vivi = vivi.filter { $0.value.video != nil }
        if let video { vivi[chiave] = Debole(video) }
        return video
    }
}

struct MisuraVideo {
    var apertoIl = Ritorno.adesso()
    var hdr: Bool?
    var codifica = ""
    var larghezza = 0
    var altezza = 0
    var fps: Double = 0
    var mbit: Double = 0
    var byteDelFile = 0
    var durata: Double = 0
    var guardato: Double = 0
    var luce: Double = 0
    var luceMassima: Double = 0
    var fermate: [Double] = []
    var avantiAlFermo: [Double] = []
    var doveAlFermo: [Double] = []
    var brevi = 0
    var salti = 0
    var giri = 0
    var consegnati = 0
    var consegna: Double = 0
    var richieste = 0
    var annullate = 0
    var ridati = 0
    var aperteAlFermo: [Int] = []
    var silenzioAlFermo: [Double] = []
    var spinte = 0
    var riaperti = 0
    var dopoAnnullo: [Double] = []
    var fineFile = 0
    var limitate = 0
    var chiesti = 0
    var inChiaro: Bool?
    var preparato: Double = 0

    @MainActor static var ultima: MisuraVideo?
    @MainActor static weak var cassetto: Cassetto?

    static let breve = 0.1
    static let daCopiare = 10
    static let posti = 12
    static let negliAppunti: TimeInterval = 10 * 60

    @MainActor static func daIncollare() -> (testo: String, quante: Int) {
        var righe = cassetto?.misureVideo(ultime: daCopiare) ?? []
        if let ultima, !righe.contains(where: { $0.apertoIl == ultima.apertoIl }) {
            righe.insert((ultima.apertoIl, ultima.aParole), at: 0)
        }
        righe = Array(righe.prefix(daCopiare))
        let testo = righe.enumerated()
            .map { "Video \($0.offset + 1) (\($0.element.apertoIl)): \($0.element.misura)" }
            .joined(separator: "\n")
        return (testo, righe.count)
    }

    var aParole: String {
        let it = Locale(identifier: "it_IT")
        let uno: (Double) -> String = { $0.formatted(.number.precision(.fractionLength(1)).locale(it)) }
        let tempo: (Double) -> String = { s in
            let t = Int(s.rounded())
            return "\(t / 60):" + String(format: "%02d", t % 60)
        }
        var pezzi = [hdr == true ? "HDR" : hdr == false ? "Non HDR" : "HDR non letto"]
        if larghezza > 0 {
            pezzi.append("\(codifica) \(larghezza)×\(altezza) \(uno(fps)) fps \(uno(mbit)) Mbit/s")
        }
        if durata > 0 { pezzi.append("durata \(tempo(durata)), guardato \(tempo(guardato))") }
        if let inChiaro {
            pezzi.append(inChiaro ? "copia provvisoria pronta in \(uno(preparato)) s" : "senza copia provvisoria")
        }
        if luceMassima > 0 { pezzi.append("luce in più \(uno(luce))× su \(uno(luceMassima))×") }
        if fermate.isEmpty {
            pezzi.append("mai fermo")
        } else {
            let totale = fermate.reduce(0, +)
            var frase = fermate.count == 1 ? "1 fermata, \(uno(totale)) s" : "\(fermate.count) fermate, \(uno(totale)) s"
            frase += ", la più lunga \(uno(fermate.max() ?? 0)) s"
            if !doveAlFermo.isEmpty {
                frase += ", al secondo " + doveAlFermo.prefix(MisuraVideo.posti).map(uno).joined(separator: " · ")
            }
            if let poco = avantiAlFermo.min(), let tanto = avantiAlFermo.max() {
                frase += ", pronto davanti \(uno(poco))–\(uno(tanto)) s"
            }
            if let poche = aperteAlFermo.min(), let tante = aperteAlFermo.max() {
                frase += ", richieste aperte \(poche)–\(tante)"
            }
            if let poco = silenzioAlFermo.min(), let tanto = silenzioAlFermo.max() {
                frase += ", ultima richiesta \(uno(poco))–\(uno(tanto)) s prima"
            }
            pezzi.append(frase)
        }
        if brevi > 0 { pezzi.append("\(brevi) esitazioni sotto \(uno(MisuraVideo.breve)) s") }
        if salti > 0 { pezzi.append("\(salti) salti") }
        if giri > 0 { pezzi.append("\(giri) giri ricominciati") }
        if spinte > 0 { pezzi.append("\(spinte) ripartenze forzate") }
        if riaperti > 0 { pezzi.append("\(riaperti) volte riaperto") }
        if consegnati > 0 {
            let mega = Double(consegnati) / 1_000_000
            var frase = "consegnati \(uno(mega)) MB"
            if byteDelFile > 0 { frase += " (\(uno(Double(consegnati) / Double(byteDelFile))) volte il file)" }
            if consegna > 0 { frase += " a \(uno(mega / consegna)) MB/s" }
            frase += " in \(richieste) richieste"
            frase += ", \(annullate) annullate, ridati \(uno(Double(ridati) / 1_000_000)) MB"
            pezzi.append(frase)
        }
        if fineFile + limitate > 0 {
            var frase = "richieste fino alla fine del file \(fineFile)"
            if limitate > 0 {
                frase += ", le altre \(limitate) di \(uno(Double(chiesti) / Double(limitate) / 1_000_000)) MB in media"
            }
            pezzi.append(frase)
        }
        if !dopoAnnullo.isEmpty {
            let ordinati = dopoAnnullo.sorted()
            let mezzo = ordinati[ordinati.count / 2]
            pezzi.append("dopo un annullo la richiesta nuova arriva in \(uno(mezzo)) s di solito, al massimo \(uno(ordinati.last ?? 0)) s")
        }
        return pezzi.joined(separator: " · ")
    }
}

final class Orologio: ObservableObject {
    @Published var secondi: Double = 0
}

@MainActor
final class Movimento: ObservableObject {

    @Published var muto = true {
        didSet {
            guard muto != oldValue else { return }
            lettore.isMuted = muto
            if !muto, inCorso { suonaOra() }
        }
    }
    @Published private(set) var inCorso = false
    @Published private(set) var inLoop = false
    @Published private(set) var pronto = false
    @Published private(set) var rotto = false
    let tempo = Orologio()
    var secondi: Double { tempo.secondi }
    @Published private(set) var durata: Double = 0
    @Published private(set) var inPausa = true

    let lettore = AVQueuePlayer()
    private var fonte: VideoCifrato?
    private var chiaro: VideoInChiaro?
    private var asset: AVAsset? { chiaro?.asset ?? fonte?.asset }
    private var fineGiro: NSObjectProtocol?
    private var anello: AVPlayerLooper?
    private var giriDellAnello: NSKeyValueObservation?
    private var giriVisti = 0
    private var primoElemento: NSKeyValueObservation?
    private var orologio: Any?
    private var stato: NSKeyValueObservation?
    private var attesa: NSKeyValueObservation?
    private var avvisi: [NSObjectProtocol] = []
    private var sveglia: Task<Void, Never>?
    private var vuoleAndare = false
    private var pacchetto: Pacchetto?
    private var posto: String?
    private var corsa: NSKeyValueObservation?
    private var misura = MisuraVideo()
    private var partito = false
    private var fermoDal: Date?
    private var inGiro = false
    private var ultimoTempo: Double?
    private var prima = MisuraVideo()

    init() {
        lettore.isMuted = true
        lettore.actionAtItemEnd = .pause
        lettore.automaticallyWaitsToMinimizeStalling = true
        stato = lettore.observe(\.rate, options: [.initial, .new]) { [weak self] lettore, _ in
            let fermo = lettore.rate == 0
            DispatchQueue.main.async {
                MainActor.assumeIsolated {
                    guard let self, self.inPausa != fermo else { return }
                    self.inPausa = fermo
                }
            }
        }
        orologio = lettore.addPeriodicTimeObserver(forInterval: CMTime(value: 1, timescale: 10), queue: .main) { [weak self] t in
            guard t.isNumeric else { return }
            MainActor.assumeIsolated { self?.tempo.secondi = t.seconds }
        }
        guardaLaCorsa()
        corsa = lettore.observe(\.timeControlStatus, options: [.new]) { [weak self] lettore, _ in
            let stato = lettore.timeControlStatus
            let motivo = lettore.reasonForWaitingToPlay
            DispatchQueue.main.async {
                MainActor.assumeIsolated { self?.segna(stato, motivo) }
            }
        }
    }

    private func segna(_ stato: AVPlayer.TimeControlStatus, _ motivo: AVPlayer.WaitingReason?) {
        guard inCorso else { return }
        switch stato {
        case .playing:
            partito = true
            inGiro = false
            chiudiFermata()
        case .waitingToPlayAtSpecifiedRate:
            guard partito, fermoDal == nil, !inGiro, !inViaggio, meta == nil,
                  motivo == .toMinimizeStalls || motivo == .evaluatingBufferingRate else { return }
            fermoDal = Date()
            misura.avantiAlFermo.append(prontoDavanti())
            let ora = lettore.currentTime()
            misura.doveAlFermo.append(ora.isNumeric ? ora.seconds : 0)
            let aperte = fonte?.aperte()
            misura.aperteAlFermo.append(aperte?.quante ?? 0)
            misura.silenzioAlFermo.append(aperte?.dallUltima ?? 0)
        default:
            chiudiFermata()
        }
        MisuraVideo.ultima = misura
    }

    private func chiudiFermata() {
        guard let dal = fermoDal else { return }
        fermoDal = nil
        let quanto = Date().timeIntervalSince(dal)
        if quanto < MisuraVideo.breve {
            misura.brevi += 1
            misura.avantiAlFermo.removeLast()
            misura.doveAlFermo.removeLast()
            misura.aperteAlFermo.removeLast()
            misura.silenzioAlFermo.removeLast()
        } else {
            misura.fermate.append(quanto)
        }
    }

    private func prontoDavanti() -> Double {
        guard let elemento = lettore.currentItem else { return 0 }
        let ora = elemento.currentTime()
        for valore in elemento.loadedTimeRanges {
            let tratto = valore.timeRangeValue
            if tratto.containsTime(ora) || tratto.start == ora {
                return max(0, CMTimeGetSeconds(CMTimeRangeGetEnd(tratto)) - CMTimeGetSeconds(ora))
            }
        }
        return 0
    }

    private func contaIlGuardato() {
        let ora = lettore.currentTime()
        guard ora.isNumeric else { return }
        let t = ora.seconds
        if let prima = ultimoTempo, lettore.timeControlStatus == .playing, t > prima, t - prima < 1.5 {
            misura.guardato += t - prima
        }
        ultimoTempo = t
    }

    private func leggiLaConsegna() {
        guard let fonte else { return }
        let c = fonte.consegna()
        misura.consegnati = prima.consegnati + c.byte
        misura.consegna = prima.consegna + c.secondi
        misura.richieste = prima.richieste + c.richieste
        misura.annullate = prima.annullate + c.annullate
        misura.ridati = prima.ridati + c.ridati
        misura.dopoAnnullo = prima.dopoAnnullo + c.dopoAnnullo
        misura.fineFile = prima.fineFile + c.fineFile
        misura.limitate = prima.limitate + c.limitate
        misura.chiesti = prima.chiesti + c.chiesti
    }

    private func guardaLaLuce() {
        contaIlGuardato()
        leggiLaConsegna()
        MisuraVideo.ultima = misura
        guard lettore.timeControlStatus == .playing,
              let schermo = UIApplication.shared.connectedScenes.compactMap({ ($0 as? UIWindowScene)?.keyWindow }).first?.screen
        else { return }
        misura.luce = max(misura.luce, Double(schermo.currentEDRHeadroom))
        misura.luceMassima = max(misura.luceMassima, Double(schermo.potentialEDRHeadroom))
        MisuraVideo.ultima = misura
    }

    private func mettiNelRegistro() {
        chiudiFermata()
        leggiLaConsegna()
        MisuraVideo.ultima = misura
        guard partito else { return }
        MisuraVideo.cassetto?.misuraVideo(misura.apertoIl, misura.aParole)
    }

    private func suonaOra() {
        let andava = lettore.rate != 0
        let cambia = Suono.cambierebbe(suona: true)
        if cambia, andava { lettore.pause() }
        Suono.metti(self, suona: true) { [weak self] in
            guard cambia, andava, let self, self.inCorso, self.lettore.rate == 0 else { return }
            self.lettore.play()
        }
    }

    private func guardaLaCorsa() {
        let centro = NotificationCenter.default
        avvisi = [
            centro.addObserver(forName: AVAudioSession.interruptionNotification, object: nil, queue: .main) { [weak self] n in
                let fine = (n.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt) == AVAudioSession.InterruptionType.ended.rawValue
                MainActor.assumeIsolated {
                    guard fine, let self, self.inCorso, self.vuoleAndare else { return }
                    self.lettore.play()
                }
            },
            centro.addObserver(forName: AVAudioSession.mediaServicesWereResetNotification, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.rifai() }
            },
        ]
    }

    private func veglia() {
        sveglia?.cancel()
        sveglia = Task { @MainActor [weak self] in
            var prima = -1.0
            var fermo = 0
            while !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(500))
                guard !Task.isCancelled, let self, self.inCorso else { return }
                self.guardaLaLuce()
                let ora = self.lettore.currentTime().seconds
                let stato = self.lettore.timeControlStatus
                if !self.vuoleAndare || stato == .paused || self.inViaggio || self.meta != nil || abs(ora - prima) > 0.01 {
                    prima = ora
                    fermo = 0
                    continue
                }
                fermo += 1
                if fermo == 3 {
                    self.misura.spinte += 1
                    self.lettore.playImmediately(atRate: 1)
                } else if fermo == 8 {
                    self.misura.riaperti += 1
                    self.rifai()
                    return
                }
            }
        }
    }

    private func rifai() {
        guard inCorso, let pacchetto, let posto else { return }
        let dove = lettore.currentTime()
        let anello = inLoop
        let andava = vuoleAndare
        if chiaro != nil {
            parti(inAnello: anello, da: dove.isNumeric ? dove : nil, andava: andava)
            return
        }
        Task { @MainActor [weak self] in
            let nuova = await Task.detached(priority: .userInitiated) {
                try? VideoCifrato(pacchetto: pacchetto, posto: posto)
            }.value
            guard let self, let nuova, self.inCorso else { return }
            self.leggiLaConsegna()
            self.prima = self.misura
            self.fonte = nuova
            self.parti(inAnello: anello, da: dove.isNumeric ? dove : nil, andava: andava)
        }
    }

    func chiudi() {
        ferma()
        if let orologio { lettore.removeTimeObserver(orologio) }
        stato?.invalidate()
        stato = nil
        corsa?.invalidate()
        corsa = nil
        for a in avvisi { NotificationCenter.default.removeObserver(a) }
        avvisi = []
        orologio = nil
        if let fineGiro { NotificationCenter.default.removeObserver(fineGiro) }
        fineGiro = nil
        lettore.removeAllItems()
        fonte = nil
        chiaro = nil
    }

    func prepara(pacchetto: Pacchetto, posto: String) async {
        guard !pronto, !rotto else { return }
        let chiaro = await Chiari.prendi(pacchetto, posto)
        var fonte: VideoCifrato?
        if chiaro == nil {
            fonte = await Task.detached(priority: .userInitiated) {
                try? VideoCifrato(pacchetto: pacchetto, posto: posto)
            }.value
        }
        guard let asset = chiaro?.asset ?? fonte?.asset, let d = try? await asset.load(.duration), d.seconds.isFinite,
              (try? await asset.load(.isPlayable)) == true else {
            rotto = true
            return
        }
        self.chiaro = chiaro
        self.fonte = fonte
        self.pacchetto = pacchetto
        self.posto = posto
        let hdr = try? await asset.loadTracks(withMediaCharacteristic: .containsHDRVideo)
        var nuova = MisuraVideo(hdr: hdr.map { !$0.isEmpty })
        nuova.durata = d.seconds
        nuova.byteDelFile = chiaro?.dimensione ?? fonte?.lettore.dimensione ?? 0
        nuova.inChiaro = chiaro != nil
        nuova.preparato = chiaro?.secondi ?? 0
        if let traccia = try? await asset.loadTracks(withMediaType: .video).first {
            if let (lato, ritmo, dati, formati) = try? await traccia.load(.naturalSize, .nominalFrameRate,
                                                                         .estimatedDataRate, .formatDescriptions) {
                nuova.larghezza = Int(abs(lato.width).rounded())
                nuova.altezza = Int(abs(lato.height).rounded())
                nuova.fps = Double(ritmo)
                nuova.mbit = Double(dati) / 1_000_000
                if let primo = formati.first {
                    let codice = CMFormatDescriptionGetMediaSubType(primo).bigEndian
                    nuova.codifica = withUnsafeBytes(of: codice) { String(decoding: $0, as: UTF8.self) }
                        .trimmingCharacters(in: .whitespaces)
                }
            }
        }
        misura = nuova
        prima = MisuraVideo()
        MisuraVideo.ultima = misura
        partito = false
        fermoDal = nil
        inGiro = false
        ultimoTempo = nil
        durata = d.seconds
        pronto = true
    }

    func unGiro() {
        parti(inAnello: false)
    }

    func inAnello() {
        parti(inAnello: true)
    }

    private func parti(inAnello: Bool, da: CMTime? = nil, andava: Bool = true) {
        guard let asset else { return }
        ferma()
        let modello = AVPlayerItem(asset: asset)
        modello.preferredForwardBufferDuration = Movimento.bufferDavanti
        inLoop = inAnello
        inCorso = true
        if inAnello {
            lettore.actionAtItemEnd = .advance
            let giro = AVPlayerLooper(player: lettore, templateItem: modello)
            anello = giro
            giriVisti = 0
            giriDellAnello = giro.observe(\.loopCount, options: [.new]) { [weak self] giro, _ in
                let quanti = giro.loopCount
                let quale = ObjectIdentifier(giro)
                DispatchQueue.main.async {
                    MainActor.assumeIsolated { self?.unGiroFatto(quale, quanti) }
                }
            }
        } else {
            lettore.actionAtItemEnd = .pause
            fineGiro = NotificationCenter.default.addObserver(
                forName: .AVPlayerItemDidPlayToEndTime, object: modello, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated {
                    guard let self else { return }
                    self.inCorso = false
                    self.vuoleAndare = false
                    Suono.basta(self)
                }
            }
            lettore.insert(modello, after: nil)
        }
        tieniCorto()
        primoElemento = lettore.observe(\.currentItem, options: [.initial, .new]) { [weak self] lettore, _ in
            guard let quale = lettore.currentItem.map(ObjectIdentifier.init) else { return }
            DispatchQueue.main.async {
                MainActor.assumeIsolated {
                    guard let self, self.primoElemento != nil, self.qui(quale),
                          let elemento = self.lettore.currentItem else { return }
                    self.primoElemento = nil
                    self.aspettaIlPrimo(elemento, da: da, andava: andava)
                }
            }
        }
    }

    static let bufferDavanti: TimeInterval = 4

    private func tieniCorto() {
        for elemento in lettore.items() where elemento.preferredForwardBufferDuration != Movimento.bufferDavanti {
            elemento.preferredForwardBufferDuration = Movimento.bufferDavanti
        }
    }

    private func unGiroFatto(_ giro: ObjectIdentifier, _ quanti: Int) {
        guard anello.map(ObjectIdentifier.init) == giro, quanti > giriVisti else { return }
        misura.giri += quanti - giriVisti
        giriVisti = quanti
        ultimoTempo = nil
        tieniCorto()
        MisuraVideo.ultima = misura
    }

    private func aspettaIlPrimo(_ elemento: AVPlayerItem, da: CMTime?, andava: Bool) {
        let quale = ObjectIdentifier(elemento)
        attesa = elemento.observe(\.status, options: [.initial, .new]) { [weak self] elemento, _ in
            let stato = elemento.status
            DispatchQueue.main.async {
                MainActor.assumeIsolated {
                    guard let self, self.qui(quale) else { return }
                    switch stato {
                    case .readyToPlay:
                        self.attesa = nil
                        if let da, da.seconds > 0.05 {
                            self.lettore.seek(to: da, toleranceBefore: .zero, toleranceAfter: .zero) { [weak self] _ in
                                DispatchQueue.main.async {
                                    MainActor.assumeIsolated {
                                        guard let self, self.qui(quale) else { return }
                                        if andava { self.avvia() }
                                    }
                                }
                            }
                        } else if andava {
                            self.avvia()
                        }
                    case .failed:
                        self.attesa = nil
                        self.lettore.play()
                    default:
                        break
                    }
                }
            }
        }
    }

    private func qui(_ quale: ObjectIdentifier) -> Bool {
        inCorso && lettore.currentItem.map(ObjectIdentifier.init) == quale
    }

    private func avvia() {
        guard lettore.rate == 0 else { return }
        vuoleAndare = true
        veglia()
        let elemento = lettore.currentItem.map(ObjectIdentifier.init)
        Suono.metti(self, suona: !muto) { [weak self] in
            guard let self, let elemento, self.qui(elemento), self.vuoleAndare, self.lettore.rate == 0 else { return }
            self.lettore.play()
        }
    }

    func ferma() {
        if inCorso { mettiNelRegistro() }
        attesa = nil
        primoElemento = nil
        lettore.pause()
        if let fineGiro { NotificationCenter.default.removeObserver(fineGiro) }
        fineGiro = nil
        giriDellAnello = nil
        anello?.disableLooping()
        anello = nil
        lettore.removeAllItems()
        meta = nil
        ripartire = false
        inLoop = false
        inCorso = false
        vuoleAndare = false
        sveglia?.cancel()
        sveglia = nil
        Suono.basta(self)
    }

    private var meta: CMTime?
    private var esatta = false
    private var inViaggio = false

    func vaiA(_ s: Double) {
        insegui(s, esatta: true)
    }

    var adesso: Double {
        if let meta { return meta.seconds }
        let t = lettore.currentTime()
        return t.isNumeric ? t.seconds : secondi
    }

    func fermaPerScorrere() -> Bool {
        let andava = lettore.timeControlStatus != .paused
        if andava { lettore.pause() }
        return andava
    }

    func guarda(_ s: Double) {
        insegui(s, esatta: false)
    }

    func riparti() {
        vuoleAndare = true
        ripartire = true
        if !inViaggio {
            ripartire = false
            lettore.play()
        }
        objectWillChange.send()
    }

    private var ripartire = false

    private func insegui(_ s: Double, esatta: Bool) {
        meta = CMTime(seconds: min(max(0, s), durata), preferredTimescale: 600)
        self.esatta = esatta
        if !inViaggio { prossimo() }
    }

    private func prossimo() {
        guard let dove = meta else { return }
        let finale = esatta
        inViaggio = true
        inGiro = true
        misura.salti += 1
        ultimoTempo = nil
        let margine = finale ? CMTime.zero : CMTime(value: 1, timescale: 20)
        lettore.currentItem?.cancelPendingSeeks()
        lettore.seek(to: dove, toleranceBefore: margine, toleranceAfter: margine) { [weak self] _ in
            DispatchQueue.main.async {
                MainActor.assumeIsolated {
                    guard let self else { return }
                    self.inViaggio = false
                    if let meta = self.meta, meta != dove || self.esatta != finale {
                        self.prossimo()
                        return
                    }
                    if finale {
                        self.meta = nil
                        self.tempo.secondi = dove.seconds
                        if self.ripartire { self.ripartire = false; self.lettore.play() }
                    }
                }
            }
        }
    }

    func fermo(_ si: Bool) {
        vuoleAndare = !si
        if si { lettore.pause() } else { lettore.play() }
    }

    func pausaOVai() {
        if !inPausa {
            vuoleAndare = false
            lettore.pause()
            return
        }
        vuoleAndare = true
        if lettore.currentItem == nil {
            parti(inAnello: inLoop)
            return
        }
        if let item = lettore.currentItem, item.duration.isNumeric,
           lettore.currentTime() >= item.duration - CMTime(value: 1, timescale: 30) {
            insegui(0, esatta: true)
            ripartire = true
            return
        }
        lettore.play()
    }
}

struct StratoVideo: UIViewRepresentable {
    let lettore: AVPlayer

    func makeUIView(context: Context) -> Vista {
        let v = Vista()
        v.strato.player = lettore
        v.strato.videoGravity = .resizeAspect
        v.backgroundColor = .clear
        return v
    }

    func updateUIView(_ v: Vista, context: Context) {
        if v.strato.player !== lettore { v.strato.player = lettore }
    }

    final class Vista: UIView {
        override static var layerClass: AnyClass { AVPlayerLayer.self }
        var strato: AVPlayerLayer { layer as! AVPlayerLayer }
        private var pronto: NSKeyValueObservation?

        override init(frame: CGRect) {
            super.init(frame: frame)
            alpha = 0
            strato.wantsExtendedDynamicRangeContent = true
            pronto = strato.observe(\.isReadyForDisplay, options: [.initial, .new]) { [weak self] strato, _ in
                let si = strato.isReadyForDisplay
                DispatchQueue.main.async {
                    guard let self else { return }
                    UIView.animate(withDuration: si ? 0.22 : 0, delay: 0, options: [.beginFromCurrentState, .curveEaseOut]) {
                        self.alpha = si ? 1 : 0
                    }
                }
            }
        }

        required init?(coder: NSCoder) { nil }
    }
}
