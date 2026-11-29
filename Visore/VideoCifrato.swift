import AVFoundation
import SwiftUI
import UIKit
import VisoreKit

@MainActor
enum Suono {
    enum Modo: Int { case muto, comeIlTelefono, sempre }

    static var scelta: Bool? {
        didSet { decidi() }
    }
    private static var chi: Set<ObjectIdentifier> = []
    private static var attuale: Modo?

    static func avvio() { decidi() }

    static func metti(_ quale: AnyObject, suona: Bool) {
        let id = ObjectIdentifier(quale)
        if suona { chi.insert(id) } else { chi.remove(id) }
        decidi()
    }

    private static func decidi() {
        let voluto: Modo = chi.isEmpty ? .muto : scelta == true ? .sempre : .comeIlTelefono
        guard voluto != attuale else { return }
        let prima = attuale
        attuale = voluto
        let sessione = AVAudioSession.sharedInstance()
        if voluto == .muto, let prima, prima != .muto {
            try? sessione.setActive(false, options: .notifyOthersOnDeactivation)
        }
        switch voluto {
        case .muto:
            try? sessione.setCategory(.ambient, mode: .default, options: [.mixWithOthers])
        case .comeIlTelefono:
            try? sessione.setCategory(.soloAmbient, mode: .moviePlayback)
        case .sempre:
            try? sessione.setCategory(.playback, mode: .moviePlayback)
        }
        try? sessione.setActive(true)
    }
}

final class Orologio: ObservableObject {
    @Published var secondi: Double = 0
}

@MainActor
final class Movimento: ObservableObject {

    @Published var muto = true {
        didSet {
            lettore.isMuted = muto
            senti()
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
    private var fineGiro: NSObjectProtocol?
    private var orologio: Any?
    private var stato: NSKeyValueObservation?
    private var attesa: NSKeyValueObservation?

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
    }

    private func senti() {
        Suono.metti(self, suona: !muto && inCorso)
    }

    func chiudi() {
        ferma()
        if let orologio { lettore.removeTimeObserver(orologio) }
        stato?.invalidate()
        stato = nil
        orologio = nil
        if let fineGiro { NotificationCenter.default.removeObserver(fineGiro) }
        fineGiro = nil
        lettore.removeAllItems()
        fonte = nil
    }

    func prepara(pacchetto: Pacchetto, posto: String) async {
        guard !pronto, !rotto else { return }
        let fonte = await Task.detached(priority: .userInitiated) {
            try? VideoCifrato(pacchetto: pacchetto, posto: posto)
        }.value
        guard let fonte, let d = try? await fonte.asset.load(.duration), d.seconds.isFinite,
              (try? await fonte.asset.load(.isPlayable)) == true else {
            rotto = true
            return
        }
        self.fonte = fonte
        durata = d.seconds
        pronto = true
    }

    func primoQuadro(lato: CGFloat) async -> UIImage? {
        guard let fonte, let quadro = try? await fonte.primoQuadro(lato: lato) else { return nil }
        return UIImage(cgImage: quadro)
    }

    func unGiro() {
        parti(inAnello: false)
    }

    func inAnello() {
        parti(inAnello: true)
    }

    private func parti(inAnello: Bool) {
        guard let fonte else { return }
        ferma()
        let elemento = AVPlayerItem(asset: fonte.asset)
        elemento.preferredForwardBufferDuration = 4
        fineGiro = NotificationCenter.default.addObserver(
            forName: .AVPlayerItemDidPlayToEndTime, object: elemento, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self else { return }
                if self.inLoop {
                    self.lettore.seek(to: .zero, toleranceBefore: .zero, toleranceAfter: .zero) { [weak self] fatto in
                        guard fatto else { return }
                        DispatchQueue.main.async {
                            MainActor.assumeIsolated {
                                guard let self, self.inLoop else { return }
                                self.lettore.play()
                            }
                        }
                    }
                } else {
                    self.inCorso = false
                    self.senti()
                }
            }
        }
        lettore.insert(elemento, after: nil)
        inLoop = inAnello
        inCorso = true
        let quale = ObjectIdentifier(elemento)
        attesa = elemento.observe(\.status, options: [.initial, .new]) { [weak self] elemento, _ in
            let stato = elemento.status
            DispatchQueue.main.async {
                MainActor.assumeIsolated {
                    guard let self, self.qui(quale) else { return }
                    switch stato {
                    case .readyToPlay:
                        self.attesa = nil
                        self.elementoPronto = true
                        self.avvia()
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

    private var elementoPronto = false
    private var visibile = false
    private var riserva: Task<Void, Never>?

    func siVede() {
        visibile = true
        avvia()
    }

    private func avvia() {
        guard elementoPronto, inCorso, lettore.rate == 0 else { return }
        guard visibile else {
            if riserva == nil {
                riserva = Task { [weak self] in
                    try? await Task.sleep(nanoseconds: 800_000_000)
                    guard !Task.isCancelled, let self else { return }
                    self.visibile = true
                    self.avvia()
                }
            }
            return
        }
        riserva?.cancel()
        riserva = nil
        senti()
        lettore.play()
    }

    func ferma() {
        attesa = nil
        elementoPronto = false
        visibile = false
        riserva?.cancel()
        riserva = nil
        lettore.pause()
        if let fineGiro { NotificationCenter.default.removeObserver(fineGiro) }
        fineGiro = nil
        lettore.removeAllItems()
        meta = nil
        ripartire = false
        inLoop = false
        inCorso = false
        senti()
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
        let andava = lettore.timeControlStatus == .playing
        if andava { lettore.pause() }
        return andava
    }

    func guarda(_ s: Double) {
        insegui(s, esatta: false)
    }

    func riparti() {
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

    func pausaOVai() {
        if !inPausa {
            lettore.pause()
            return
        }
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
    var siVede: () -> Void = {}

    func makeUIView(context: Context) -> Vista {
        let v = Vista()
        v.siVede = siVede
        v.strato.player = lettore
        v.strato.videoGravity = .resizeAspect
        v.backgroundColor = .clear
        return v
    }

    func updateUIView(_ v: Vista, context: Context) {
        v.siVede = siVede
        if v.strato.player !== lettore { v.strato.player = lettore }
    }

    final class Vista: UIView {
        override static var layerClass: AnyClass { AVPlayerLayer.self }
        var strato: AVPlayerLayer { layer as! AVPlayerLayer }
        private var pronto: NSKeyValueObservation?
        var siVede: () -> Void = {}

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
                    } completion: { _ in
                        if si, self.strato.isReadyForDisplay { self.siVede() }
                    }
                }
            }
        }

        required init?(coder: NSCoder) { nil }
    }
}
