import AVFoundation
import Foundation

public final class VideoInChiaro {

    public static var cartella: URL {
        FileManager.default.temporaryDirectory.appendingPathComponent("video-in-chiaro", isDirectory: true)
    }

    public let url: URL
    public let asset: AVURLAsset
    public let dimensione: Int
    public let secondi: Double

    public convenience init(pacchetto: Pacchetto, posto: String) throws {
        try self.init(lettore: pacchetto.lettore(posto), cartella: VideoInChiaro.cartella)
    }

    public init(lettore: LettoreCifrato, cartella: URL) throws {
        let via = CFAbsoluteTimeGetCurrent()
        let fm = FileManager.default
        try fm.createDirectory(at: cartella, withIntermediateDirectories: true,
                               attributes: [.protectionKey: FileProtectionType.complete])
        var dentro = cartella
        var fuori = URLResourceValues()
        fuori.isExcludedFromBackup = true
        try? dentro.setResourceValues(fuori)
        let testa = try lettore.leggi(da: 0, quanti: 12)
        let marca = testa.count >= 12 ? String(decoding: testa[testa.startIndex + 8..<testa.startIndex + 12], as: UTF8.self) : ""
        let url = cartella.appendingPathComponent(UUID().uuidString + (marca == "qt  " ? ".mov" : ".mp4"))
        guard fm.createFile(atPath: url.path, contents: nil, attributes: [.protectionKey: FileProtectionType.complete])
        else { throw CocoaError(.fileWriteUnknown) }
        do {
            let scrittore = try FileHandle(forWritingTo: url)
            defer { try? scrittore.close() }
            var dove = 0
            while dove < lettore.dimensione {
                try autoreleasepool {
                    let pezzo = try lettore.leggi(da: dove, quanti: Chiave.blocco)
                    guard !pezzo.isEmpty else { throw ErroreVisore.fileRovinato }
                    try scrittore.write(contentsOf: pezzo)
                    dove += pezzo.count
                }
            }
            try scrittore.synchronize()
            guard try fm.attributesOfItem(atPath: url.path)[.size] as? Int == lettore.dimensione
            else { throw ErroreVisore.fileRovinato }
        } catch {
            try? fm.removeItem(at: url)
            throw error
        }
        self.url = url
        dimensione = lettore.dimensione
        asset = AVURLAsset(url: url)
        secondi = CFAbsoluteTimeGetCurrent() - via
    }

    deinit { try? FileManager.default.removeItem(at: url) }

    public static func pulisci() {
        try? FileManager.default.removeItem(at: cartella)
    }
}
