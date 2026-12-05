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
        var consegnatiAMezzo = 0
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
            if misura.consegnatiAMezzo == 0, Date().timeIntervalSince(partenza) > 0.5 {
                misura.consegnatiAMezzo = fonte.consegnati()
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

    func testLaCopiaProvvisoriaEUgualeAlVideoESiCancella() async throws {
        let (url, dimensione) = try await videoCifrato()
        let lettore = try LettoreCifrato(chiave: chiave(), url: url, posto: VideoCifratoTests.posto)
        let cartella = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: cartella) }
        var copia: VideoInChiaro? = try VideoInChiaro(lettore: lettore, cartella: cartella)
        let file = try XCTUnwrap(copia?.url)
        XCTAssertEqual(copia?.dimensione, dimensione)
        XCTAssertEqual(file.pathExtension, "mov")
        XCTAssertEqual(try Data(contentsOf: file), try lettore.leggi(da: 0, quanti: dimensione))
        let durata = try await XCTUnwrap(copia).asset.load(.duration)
        XCTAssertEqual(durata.seconds, Double(VideoCifratoTests.secondi), accuracy: 0.1)
        copia = nil
        XCTAssertFalse(FileManager.default.fileExists(atPath: file.path))
    }

    func testLaCopiaProvvisoriaSuonaDallInizioAllaFineSenzaFermarsi() async throws {
        let (url, _) = try await videoCifrato()
        let lettore = try LettoreCifrato(chiave: chiave(), url: url, posto: VideoCifratoTests.posto)
        let cartella = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: cartella) }
        let copia = try VideoInChiaro(lettore: lettore, cartella: cartella)
        let elemento = AVPlayerItem(asset: copia.asset)
        let giocatore = AVPlayer(playerItem: elemento)
        giocatore.isMuted = true
        let finito = expectation(forNotification: .AVPlayerItemDidPlayToEndTime, object: elemento)
        var fermate = 0
        let guardia = giocatore.observe(\.timeControlStatus, options: [.new]) { g, _ in
            if g.timeControlStatus == .waitingToPlayAtSpecifiedRate, g.currentTime().seconds > 0.1 { fermate += 1 }
        }
        giocatore.play()
        await fulfillment(of: [finito], timeout: Double(VideoCifratoTests.secondi) + 20)
        guardia.invalidate()
        XCTAssertEqual(fermate, 0)
    }

    func testUnVideoPesanteSuonaDallInizioAllaFineSenzaFermarsi() async throws {
        let (fonte, dimensione) = try await fonte()
        let durata = Double(VideoCifratoTests.secondi)
        let m = await suona(fonte, per: durata + 8)
        print("VIDEO avvio \(m.avvio ?? -1) fermate \(m.fermate) fotogrammi \(m.fotogrammi) fine \(m.fine ?? -1) mega \(dimensione / 1_000_000) primo secondo \(m.consegnatiAlPrimoSecondo / 1_000_000)")
        let c = fonte.consegna()
        print("CONSEGNA byte \(c.byte) ridati \(c.ridati) richieste \(c.richieste) annullate \(c.annullate)")
        XCTAssertLessThanOrEqual(c.byte - c.ridati, dimensione)
        XCTAssertGreaterThan(c.byte - c.ridati, dimensione * 9 / 10)
        XCTAssertNotNil(fonte.aperte().dallUltima)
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
        let (fonte, dimensione) = try await fonte()
        let durata = Double(VideoCifratoTests.secondi)
        let primo = await suona(fonte, per: durata + 8)
        let secondo = await suona(fonte, per: durata + 8)
        print("ANCORA avvio \(secondo.avvio ?? -1) fermate \(secondo.fermate) fine \(secondo.fine ?? -1)")
        let c = fonte.consegna()
        XCTAssertGreaterThan(c.ridati, 0)
        XCTAssertLessThanOrEqual(c.byte - c.ridati, dimensione)
        XCTAssertNotNil(primo.fine)
        XCTAssertLessThan(secondo.avvio ?? 99, 1.5)
        XCTAssertEqual(secondo.fermate, 0)
        XCTAssertNotNil(secondo.fine)
    }

    func testDosatoSuonaSenzaFermarsiESenzaCorrereTroppoAvanti() async throws {
        let (fonte, dimensione) = try await fonte()
        let durata = Double(VideoCifratoTests.secondi)
        let ritmo = Double(dimensione) / durata
        fonte.dosa(byteAlSecondo: ritmo)
        let m = await suona(fonte, per: durata + 8)
        let c = fonte.consegna()
        print("DOSATO avvio \(m.avvio ?? -1) fermate \(m.fermate) fine \(m.fine ?? -1) mezzo \(m.consegnatiAMezzo) annullate \(c.annullate) ridati \(c.ridati)")
        let tetto = VideoCifrato.capienza(ritmo: ritmo) + ritmo * VideoCifrato.volte * 0.6 + 1024 * 1024
        XCTAssertLessThanOrEqual(Double(m.consegnatiAMezzo), tetto)
        XCTAssertLessThanOrEqual(c.byte - c.ridati, dimensione)
        XCTAssertGreaterThan(c.byte - c.ridati, dimensione * 9 / 10)
        XCTAssertLessThan(m.avvio ?? 99, 1.5)
        XCTAssertEqual(m.fermate, 0)
        XCTAssertNotNil(m.fine)
        XCTAssertLessThan(m.fine ?? 99, durata + 2)
    }

    func testLaDoseRispettaVelocitaEAnticipo() {
        let ritmo = 10_000_000.0
        let pieno = VideoCifrato.capienza(ritmo: ritmo)
        XCTAssertEqual(pieno, 10_000_000)
        XCTAssertEqual(VideoCifrato.attesa(ritmo: ritmo, gettoni: pieno, dati: 0, tempo: 0, quanti: 1_000_000), 0)
        XCTAssertEqual(VideoCifrato.attesa(ritmo: ritmo, gettoni: 0, dati: 0, tempo: 0, quanti: 1_000_000), 1_000_000 / (ritmo * VideoCifrato.volte), accuracy: 1e-9)
        XCTAssertEqual(VideoCifrato.attesa(ritmo: ritmo, gettoni: pieno, dati: 80_000_000, tempo: 0, quanti: 1_000_000), 1_000_000 / (2 * ritmo), accuracy: 1e-9)
        XCTAssertEqual(VideoCifrato.attesa(ritmo: ritmo, gettoni: pieno, dati: 99_000_000, tempo: 1, quanti: 1_000_000), 0)
        XCTAssertEqual(VideoCifrato.attesa(ritmo: 100_000, gettoni: VideoCifrato.capienza(ritmo: 100_000), dati: 0, tempo: 0, quanti: 1_048_576), 0)
    }
}
