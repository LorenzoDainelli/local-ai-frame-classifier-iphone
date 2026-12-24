import Foundation
import XCTest
@testable import LocBoxKit

final class CartaTests: XCTestCase {

    let essenziale: [String: Any] = [
        "archivio": "49d1b8209ad36ea8", "sale": "000102030405060708090a0b0c0d0e0f", "prova": "00",
        "versione_formato": 2, "stato": "completo", "kdf": "scrypt",
        "n": 262144, "r": 8, "p": 1, "blocco": 1048576, "cifra": "AES-256-GCM",
    ]

    func carta(_ campi: [String: Any]) throws -> Carta {
        try JSONDecoder().decode(Carta.self, from: JSONSerialization.data(withJSONObject: campi))
    }

    func testLaCartaSenzaRiassuntoSiLegge() throws {
        let c = try carta(essenziale)
        XCTAssertEqual(c.telefono, "")
        XCTAssertEqual(c.quantiScatti, 0)
        XCTAssertEqual(c.quantiVideo, 0)
        XCTAssertEqual(c.dalGiorno, "")
        XCTAssertEqual(c.alGiorno, "")
        XCTAssertTrue(c.completa)
    }

    func testLaCartaVecchiaColRiassuntoSiLeggeAncora() throws {
        var campi = essenziale
        campi["telefono"] = "iPhone"
        campi["quanti_scatti"] = 7
        campi["quanti_video"] = 2
        campi["dal_giorno"] = "2020-01-01"
        campi["al_giorno"] = "2020-01-02"
        let c = try carta(campi)
        XCTAssertEqual(c.telefono, "iPhone")
        XCTAssertEqual(c.quantiScatti, 7)
        XCTAssertEqual(c.alGiorno, "2020-01-02")
    }

    func testSenzaQuelloCheServePerAprireLaCartaERovinata() {
        for chiave in ["sale", "prova", "n", "versione_formato", "stato"] {
            var campi = essenziale
            campi.removeValue(forKey: chiave)
            XCTAssertThrowsError(try carta(campi), chiave)
        }
    }

    func testIlRiassuntoVieneDalDatabaseCifrato() throws {
        let c = try carta(essenziale)
        let r = RiassuntoDellaCarta(carta: c, informazioni: [
            "telefono": "iPhone", "quanti_scatti": "5", "quanti_video": "1",
            "dal_giorno": "2021-03-14", "al_giorno": "2021-04-02",
        ])
        XCTAssertEqual(r.telefono, "iPhone")
        XCTAssertEqual(r.quantiScatti, 5)
        XCTAssertEqual(r.quantiVideo, 1)
        XCTAssertEqual(r.dalGiorno, "2021-03-14")
        XCTAssertEqual(r.alGiorno, "2021-04-02")
    }

    func testUnPacchettoVecchioPrendeIlRiassuntoDallaCarta() throws {
        var campi = essenziale
        campi["telefono"] = "iPhone"
        campi["quanti_scatti"] = 7
        campi["quanti_video"] = 2
        campi["dal_giorno"] = "2020-01-01"
        campi["al_giorno"] = "2020-01-02"
        let r = RiassuntoDellaCarta(carta: try carta(campi), informazioni: ["quanti_scatti": "7"])
        XCTAssertEqual(r.telefono, "iPhone")
        XCTAssertEqual(r.quantiVideo, 2)
        XCTAssertEqual(r.dalGiorno, "2020-01-01")
    }
}
