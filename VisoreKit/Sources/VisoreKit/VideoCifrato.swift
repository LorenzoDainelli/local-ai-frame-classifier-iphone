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

    private var attese: [AVAssetResourceLoadingRequest] = []
    private var turno = 0
    private var alLavoro = false
    private var consegnato = 0

    func consegnati() -> Int { coda.sync { consegnato } }

    public func primoQuadro(lato: CGFloat) async throws -> CGImage {
        let generatore = AVAssetImageGenerator(asset: asset)
        generatore.appliesPreferredTrackTransform = true
        generatore.requestedTimeToleranceBefore = .zero
        generatore.requestedTimeToleranceAfter = .zero
        generatore.maximumSize = CGSize(width: lato, height: lato)
        if #available(iOS 18.0, macOS 15.0, *) { generatore.dynamicRangePolicy = .matchSource }
        return try await generatore.image(at: .zero).image
    }

    public func resourceLoader(_ resourceLoader: AVAssetResourceLoader,
                        shouldWaitForLoadingOfRequestedResource richiesta: AVAssetResourceLoadingRequest) -> Bool {
        if let info = richiesta.contentInformationRequest {
            info.contentType = tipo
            info.contentLength = Int64(lettore.dimensione)
            info.isByteRangeAccessSupported = true
        }
        guard richiesta.dataRequest != nil else {
            richiesta.finishLoading()
            return true
        }
        attese.append(richiesta)
        if !alLavoro {
            alLavoro = true
            coda.async { [weak self] in self?.unPasso() }
        }
        return true
    }

    public func resourceLoader(_ resourceLoader: AVAssetResourceLoader,
                        didCancel richiesta: AVAssetResourceLoadingRequest) {
        attese.removeAll { $0 === richiesta }
    }

    private func unPasso() {
        attese.removeAll { $0.isCancelled || $0.isFinished }
        guard !attese.isEmpty else {
            alLavoro = false
            return
        }
        turno = (turno + 1) % attese.count
        let richiesta = attese[turno]
        guard let dati = richiesta.dataRequest else {
            attese.remove(at: turno)
            richiesta.finishLoading()
            coda.async { [weak self] in self?.unPasso() }
            return
        }
        let fine = dati.requestsAllDataToEndOfResource
            ? lettore.dimensione
            : min(lettore.dimensione, Int(dati.requestedOffset) + dati.requestedLength)
        let dove = max(Int(dati.currentOffset), Int(dati.requestedOffset))
        if dove >= fine {
            attese.remove(at: turno)
            richiesta.finishLoading()
        } else {
            do {
                let finoA = min(fine, (dove / VideoCifrato.pezzo + 1) * VideoCifrato.pezzo)
                let pezzo = try lettore.leggi(da: dove, quanti: finoA - dove)
                if pezzo.isEmpty {
                    attese.remove(at: turno)
                    richiesta.finishLoading()
                } else {
                    dati.respond(with: pezzo)
                    consegnato += pezzo.count
                }
            } catch {
                attese.remove(at: turno)
                richiesta.finishLoading(with: error)
            }
        }
        coda.async { [weak self] in self?.unPasso() }
    }
}
