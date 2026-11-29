import AVFoundation
import CoreVideo
import XCTest
@testable import VisoreKit

final class VideoCifratoTests: XCTestCase {

    static let lato = (1280, 720)
    static let fotogrammi = 30
    static let secondi = 10
    static let posto = "video/ab/pesante"

    static var pronto: (url: URL, dimensione: Int)?

    func chiave() throws -> Chiave {
        let cartella = Bundle.module.url(forResource: "Vettori", withExtension: nil)!
        return try Chiave.dallaPassword("cavallo-finto-42", carta: try Carta.leggi(cartella: cartella))
    }

    func videoCifrato() async throws -> (url: URL, dimensione: Int) {
        if let pronto = VideoCifratoTests.pronto { return pronto }
        let chiaro = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".mov")
        defer { try? FileManager.default.removeItem(at: chiaro) }
        try await scrivi(chiaro)
        let dati = try Data(contentsOf: chiaro)
        let cifrato = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".bin")
        try chiave().cifra(dati, posto: VideoCifratoTests.posto).write(to: cifrato)
        let fatto = (cifrato, dati.count)
        VideoCifratoTests.pronto = fatto
        return fatto
    }

    func scrivi(_ url: URL) async throws {
        let (w, h) = VideoCifratoTests.lato
        let scrittore = try AVAssetWriter(outputURL: url, fileType: .mov)
        let entrata = AVAssetWriterInput(mediaType: .video, outputSettings: [
            AVVideoCodecKey: AVVideoCodecType.h264,
            AVVideoWidthKey: w,
            AVVideoHeightKey: h,
            AVVideoCompressionPropertiesKey: [
                AVVideoAverageBitRateKey: 50_000_000,
                AVVideoMaxKeyFrameIntervalKey: VideoCifratoTests.fotogrammi,
            ],
        ])
        entrata.expectsMediaDataInRealTime = false
        let adattatore = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: entrata, sourcePixelBufferAttributes: [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
            kCVPixelBufferWidthKey as String: w,
            kCVPixelBufferHeightKey as String: h,
        ])
        scrittore.add(entrata)
        XCTAssertTrue(scrittore.startWriting())
        scrittore.startSession(atSourceTime: .zero)
        var generatore = SystemRandomNumberGenerator()
        let totale = VideoCifratoTests.fotogrammi * VideoCifratoTests.secondi
        for i in 0..<totale {
            while !entrata.isReadyForMoreMediaData { try await Task.sleep(nanoseconds: 2_000_000) }
            var buffer: CVPixelBuffer?
            CVPixelBufferPoolCreatePixelBuffer(nil, adattatore.pixelBufferPool!, &buffer)
            let b = try XCTUnwrap(buffer)
            CVPixelBufferLockBaseAddress(b, [])
            let base = CVPixelBufferGetBaseAddress(b)!.assumingMemoryBound(to: UInt64.self)
            let quanti = CVPixelBufferGetBytesPerRow(b) * h / 8
            for k in 0..<quanti { base[k] = generatore.next() }
            CVPixelBufferUnlockBaseAddress(b, [])
            XCTAssertTrue(adattatore.append(b, withPresentationTime: CMTime(value: CMTimeValue(i), timescale: CMTimeScale(VideoCifratoTests.fotogrammi))))
        }
        entrata.markAsFinished()
        await scrittore.finishWriting()
        XCTAssertEqual(scrittore.status, .completed, "\(String(describing: scrittore.error))")
    }

    struct Misura {
        var avvio: Double?
        var fermate = 0
        var fotogrammi = 0
        var fine: Double?
        var consegnatiAlPrimoSecondo = 0
    }

    @MainActor
    func suona(_ fonte: VideoCifrato, per limite: Double, da: Double = 0) async -> Misura {
        let elemento = AVPlayerItem(asset: fonte.asset)
        elemento.preferredForwardBufferDuration = 4
        let uscita = AVPlayerItemVideoOutput(pixelBufferAttributes: [kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA])
        elemento.add(uscita)
        let lettore = AVPlayer(playerItem: elemento)
        lettore.automaticallyWaitsToMinimizeStalling = true
        lettore.isMuted = true
        var misura = Misura()
        let partenza = Date()
        var finito = false
        let osservatore = NotificationCenter.default.addObserver(forName: .AVPlayerItemDidPlayToEndTime, object: elemento, queue: .main) { _ in
            finito = true
        }
        defer { NotificationCenter.default.removeObserver(osservatore) }
        if da > 0 { await lettore.seek(to: CMTime(seconds: da, preferredTimescale: 600), toleranceBefore: .zero, toleranceAfter: .zero) }
        lettore.play()
        var prima = lettore.timeControlStatus
        while Date().timeIntervalSince(partenza) < limite, !finito {
            let ora = lettore.timeControlStatus
            if ora == .playing, misura.avvio == nil { misura.avvio = Date().timeIntervalSince(partenza) }
            if prima == .playing, ora == .waitingToPlayAtSpecifiedRate { misura.fermate += 1 }
            prima = ora
            let t = uscita.itemTime(forHostTime: CACurrentMediaTime())
            if uscita.hasNewPixelBuffer(forItemTime: t), uscita.copyPixelBuffer(forItemTime: t, itemTimeForDisplay: nil) != nil {
                misura.fotogrammi += 1
            }
            if misura.consegnatiAlPrimoSecondo == 0, Date().timeIntervalSince(partenza) > 1 {
                misura.consegnatiAlPrimoSecondo = fonte.consegnati()
            }
            try? await Task.sleep(nanoseconds: 4_000_000)
        }
        if finito { misura.fine = Date().timeIntervalSince(partenza) }
        lettore.pause()
        return misura
    }

    func fonte() async throws -> (VideoCifrato, Int) {
        let (url, dimensione) = try await videoCifrato()
        let lettore = try LettoreCifrato(chiave: chiave(), url: url, posto: VideoCifratoTests.posto)
        XCTAssertEqual(lettore.dimensione, dimensione)
        return (VideoCifrato(lettore: lettore), dimensione)
    }

    func testUnVideoPesanteSuonaDallInizioAllaFineSenzaFermarsi() async throws {
        let (fonte, dimensione) = try await fonte()
        let durata = Double(VideoCifratoTests.secondi)
        let m = await suona(fonte, per: durata + 8)
        print("VIDEO avvio \(m.avvio ?? -1) fermate \(m.fermate) fotogrammi \(m.fotogrammi) fine \(m.fine ?? -1) mega \(dimensione / 1_000_000) primo secondo \(m.consegnatiAlPrimoSecondo / 1_000_000)")
        XCTAssertNotNil(m.avvio)
        XCTAssertLessThan(m.avvio ?? 99, 1.5)
        XCTAssertEqual(m.fermate, 0)
        XCTAssertNotNil(m.fine)
        XCTAssertLessThan(m.fine ?? 99, durata + 2)
        XCTAssertGreaterThan(m.fotogrammi, VideoCifratoTests.fotogrammi * VideoCifratoTests.secondi * 8 / 10)
    }

    func testDopoUnSaltoAMetaRipartESubito() async throws {
        let (fonte, _) = try await fonte()
        let durata = Double(VideoCifratoTests.secondi)
        let m = await suona(fonte, per: durata, da: durata / 2)
        print("SALTO avvio \(m.avvio ?? -1) fermate \(m.fermate) fotogrammi \(m.fotogrammi) fine \(m.fine ?? -1)")
        XCTAssertLessThan(m.avvio ?? 99, 1.5)
        XCTAssertEqual(m.fermate, 0)
        XCTAssertNotNil(m.fine)
    }

    func testDueVolteDiFilaLoStessoVideoSuonaDiNuovo() async throws {
        let (fonte, _) = try await fonte()
        let durata = Double(VideoCifratoTests.secondi)
        let primo = await suona(fonte, per: durata + 8)
        let secondo = await suona(fonte, per: durata + 8)
        print("ANCORA avvio \(secondo.avvio ?? -1) fermate \(secondo.fermate) fine \(secondo.fine ?? -1)")
        XCTAssertNotNil(primo.fine)
        XCTAssertLessThan(secondo.avvio ?? 99, 1.5)
        XCTAssertEqual(secondo.fermate, 0)
        XCTAssertNotNil(secondo.fine)
    }

    func testIlPrimoFotogrammaEsceSubitoDalVideoCifrato() async throws {
        let (fonte, _) = try await fonte()
        let partenza = Date()
        let quadro = try await fonte.primoQuadro(lato: 1200)
        let tempo = Date().timeIntervalSince(partenza)
        print("PRIMO tempo \(tempo) lato \(quadro.width)x\(quadro.height)")
        XCTAssertLessThan(tempo, 1.0)
        XCTAssertLessThanOrEqual(max(quadro.width, quadro.height), 1200)
        XCTAssertGreaterThan(max(quadro.width, quadro.height), 600)
    }
}
