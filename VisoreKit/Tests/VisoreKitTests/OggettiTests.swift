import Foundation
import SQLite3
import XCTest
@testable import VisoreKit

final class OggettiTests: XCTestCase {

    static let base = """
    CREATE TABLE informazioni (chiave TEXT PRIMARY KEY, valore TEXT NOT NULL);
    CREATE TABLE scatti (id INTEGER PRIMARY KEY, impronta TEXT NOT NULL UNIQUE, genere TEXT NOT NULL,
      giorno TEXT, data_locale TEXT, istante_utc TEXT, origine_data TEXT NOT NULL, larghezza INTEGER,
      altezza INTEGER, durata_ms INTEGER, latitudine REAL, longitudine REAL, luogo_id INTEGER, nota TEXT,
      posto TEXT NOT NULL, posto_movimento TEXT, mini TEXT, dimensione INTEGER NOT NULL);
    CREATE TABLE nodi (id INTEGER PRIMARY KEY, genitore_id INTEGER, nome TEXT NOT NULL,
      posizione INTEGER NOT NULL DEFAULT 0, quanti INTEGER NOT NULL DEFAULT 0, quanti_col_ramo INTEGER NOT NULL DEFAULT 0);
    CREATE TABLE etichette (scatto_id INTEGER NOT NULL, nodo_id INTEGER NOT NULL, origine TEXT NOT NULL,
      PRIMARY KEY (scatto_id, nodo_id));
    CREATE TABLE persone (id INTEGER PRIMARY KEY, nome TEXT NOT NULL, volto TEXT, quanti INTEGER NOT NULL DEFAULT 0,
      dal_giorno TEXT, al_giorno TEXT);
    CREATE TABLE persone_negli_scatti (scatto_id INTEGER NOT NULL, persona_id INTEGER NOT NULL, origine TEXT NOT NULL,
      PRIMARY KEY (scatto_id, persona_id));
    CREATE TABLE insieme (persona_id INTEGER NOT NULL, altra_id INTEGER NOT NULL, quante INTEGER NOT NULL,
      PRIMARY KEY (persona_id, altra_id));
    CREATE TABLE luoghi (id INTEGER PRIMARY KEY, nome TEXT, latitudine REAL, longitudine REAL, quanti INTEGER NOT NULL DEFAULT 0);
    CREATE TABLE parole (scatto_id INTEGER NOT NULL, parola TEXT NOT NULL, PRIMARY KEY (scatto_id, parola));
    INSERT INTO luoghi VALUES (1, 'Firenze', NULL, NULL, 3), (2, 'Lucca', NULL, NULL, 1);
    INSERT INTO scatti (id, impronta, genere, giorno, istante_utc, origine_data, luogo_id, nota, posto, dimensione) VALUES
      (1, 'a', 'foto',  '2019-05-01', '2019-05-01T08:00:00Z', 'exif', 1, NULL, 'foto/1', 1),
      (2, 'b', 'live',  '2019-05-01', '2019-05-01T09:00:00Z', 'exif', 1, NULL, 'foto/2', 1),
      (3, 'c', 'video', '2020-07-15', '2020-07-15T10:00:00Z', 'exif', 2, NULL, 'foto/3', 1),
      (4, 'd', 'foto',  '2021-01-02', '2021-01-02T11:00:00Z', 'exif', 1, NULL, 'foto/4', 1),
      (5, 'e', 'video', NULL, NULL, 'dedotta', NULL, NULL, 'foto/5', 1);
    INSERT INTO nodi VALUES (1, NULL, 'Gite', 0, 2, 2);
    INSERT INTO etichette VALUES (1, 1, 'utente'), (3, 1, 'utente');
    INSERT INTO persone VALUES (1, 'Anna', NULL, 3, '2019-05-01', '2021-01-02');
    INSERT INTO persone_negli_scatti VALUES (1, 1, 'volto'), (2, 1, 'volto'), (4, 1, 'volto');
    """

    static let oggetti = """
    CREATE TABLE oggetti (id INTEGER PRIMARY KEY, genitore_id INTEGER, nome TEXT NOT NULL,
      quanti INTEGER NOT NULL DEFAULT 0, quanti_col_ramo INTEGER NOT NULL DEFAULT 0);
    CREATE TABLE oggetti_negli_scatti (scatto_id INTEGER NOT NULL, oggetto_id INTEGER NOT NULL,
      PRIMARY KEY (scatto_id, oggetto_id));
    """

    static let conOggetti = oggetti + """
    INSERT INTO oggetti VALUES (1, NULL, 'Telefono', 1, 3), (2, 1, 'iPhone 13', 2, 2), (3, NULL, 'bicicletta', 3, 3),
      (5, 1, 'Pixel', 0, 0);
    INSERT INTO oggetti_negli_scatti VALUES (1, 2), (2, 1), (4, 2), (2, 3), (3, 3), (5, 3);
    """

    func file(_ sql: String) throws -> URL {
        let dove = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".db")
        var db: OpaquePointer?
        XCTAssertEqual(sqlite3_open(dove.path, &db), SQLITE_OK)
        XCTAssertEqual(sqlite3_exec(db, OggettiTests.base + sql, nil, nil, nil), SQLITE_OK)
        sqlite3_close(db)
        return dove
    }

    func archivio(_ sql: String) throws -> Archivio {
        let dove = try file(sql)
        defer { try? FileManager.default.removeItem(at: dove) }
        return try Archivio(dati: try Data(contentsOf: dove))
    }

    func ids(_ a: Archivio, _ f: Filtro) throws -> [Int64] { try a.scatti(filtro: f).map(\.id) }

    func testIlPadreComprendeIFigli() throws {
        let a = try archivio(OggettiTests.conOggetti)
        XCTAssertTrue(a.conOggetti)
        XCTAssertEqual(try ids(a, Filtro(oggetti: [1])), [4, 2, 1])
        XCTAssertEqual(try ids(a, Filtro(oggetti: [2])), [4, 1])
        XCTAssertEqual(try ids(a, Filtro(oggetti: [3])), [3, 2, 5])
        XCTAssertEqual(try ids(a, Filtro(oggetti: [5])), [])
        XCTAssertEqual(try a.quanti(filtro: Filtro(oggetti: [1])), 3)
    }

    func testSiSommaCongliAltriFiltri() throws {
        let a = try archivio(OggettiTests.conOggetti)
        XCTAssertEqual(try ids(a, Filtro(oggetti: [1, 3])), [2])
        XCTAssertEqual(try ids(a, Filtro(persone: [1], oggetti: [3])), [2])
        XCTAssertEqual(try ids(a, Filtro(oggetti: [2], anno: "2019")), [1])
        XCTAssertEqual(try ids(a, Filtro(oggetti: [3], genere: "video")), [3, 5])
        XCTAssertEqual(try ids(a, Filtro(oggetti: [3], nodo: 1)), [3])
        XCTAssertEqual(try ids(a, Filtro(oggetti: [1], luogo: 2)), [])
        XCTAssertFalse(Filtro(oggetti: [1]).vuoto)
        for f in [Filtro(oggetti: [1]), Filtro(oggetti: [3], vecchiePrima: true), Filtro(persone: [1], oggetti: [2])] {
            XCTAssertEqual(try a.giorni(filtro: f).map(\.quanti).reduce(0, +), try a.quanti(filtro: f))
        }
    }

    func testLAlberoSiScendeUnLivelloAllaVolta() throws {
        let a = try archivio(OggettiTests.conOggetti)
        let cima = try a.oggettiConFigli(figliDi: nil)
        XCTAssertEqual(cima.map(\.oggetto.nome), ["bicicletta", "Telefono"])
        XCTAssertEqual(cima.map(\.figli), [false, true])
        XCTAssertEqual(cima.map(\.oggetto.quantiColRamo), [3, 3])
        let sotto = try a.oggettiConFigli(figliDi: 1)
        XCTAssertEqual(sotto.map(\.oggetto.nome), ["iPhone 13"])
        XCTAssertEqual(sotto.first?.oggetto.genitoreId, 1)
        XCTAssertEqual(try a.oggettiConFigli(figliDi: 2).count, 0)
        XCTAssertEqual(try a.oggetto(2)?.nome, "iPhone 13")
        XCTAssertNil(try a.oggetto(99))
    }

    func testDettagliERicerca() throws {
        let a = try archivio(OggettiTests.conOggetti)
        XCTAssertEqual(try a.dettagli(2).oggetti.map(\.nome), ["bicicletta", "Telefono"])
        XCTAssertEqual(try a.dettagli(4).oggetti.map(\.nome), ["iPhone 13"])
        XCTAssertEqual(try a.dettagli(1).persone.map(\.nome), ["Anna"])
        XCTAssertEqual(try a.trovati("iph").oggetti.map(\.nome), ["iPhone 13"])
        XCTAssertEqual(try a.trovati("13").oggetti.map(\.nome), ["iPhone 13"])
        XCTAssertEqual(try a.trovati("BICI").oggetti.map(\.nome), ["bicicletta"])
        XCTAssertEqual(try a.trovati("pixel").oggetti, [])
        XCTAssertTrue(try a.trovati("pixel").vuoto)
        XCTAssertFalse(try a.trovati("tele").vuoto)
        XCTAssertEqual(try a.trovati("%").oggetti, [])
    }

    func testUnPacchettoVecchioSenzaOggettiSiApreLostesso() throws {
        let a = try archivio("")
        XCTAssertFalse(a.conOggetti)
        XCTAssertEqual(try a.oggettiConFigli(figliDi: nil).count, 0)
        XCTAssertNil(try a.oggetto(1))
        XCTAssertEqual(try a.dettagli(1).oggetti, [])
        XCTAssertEqual(try a.dettagli(1).persone.map(\.nome), ["Anna"])
        XCTAssertEqual(try a.trovati("an").oggetti, [])
        XCTAssertEqual(try a.trovati("an").persone.map(\.nome), ["Anna"])
        XCTAssertEqual(try ids(a, Filtro()), [4, 3, 2, 1, 5])
        XCTAssertEqual(try ids(a, Filtro(oggetti: [1])), [])
        XCTAssertEqual(try a.quanti(filtro: Filtro(persone: [1], oggetti: [1])), 0)
    }

    func testUnPacchettoVecchioLettoDalFileSiApreLostesso() throws {
        let dove = try file("")
        defer { try? FileManager.default.removeItem(at: dove) }
        let a = try Archivio(percorso: dove)
        XCTAssertFalse(a.conOggetti)
        XCTAssertEqual(try a.oggettiConFigli(figliDi: nil).count, 0)
        XCTAssertEqual(try ids(a, Filtro(oggetti: [1])), [])
        XCTAssertEqual(try ids(a, Filtro(persone: [1])), [4, 2, 1])
    }

    func testTabelleVuoteVuolDireNessunOggetto() throws {
        let a = try archivio(OggettiTests.oggetti)
        XCTAssertFalse(a.conOggetti)
        XCTAssertEqual(try a.oggettiConFigli(figliDi: nil).count, 0)
        XCTAssertEqual(try ids(a, Filtro(oggetti: [1])), [])
        let solo = try archivio(OggettiTests.oggetti + "INSERT INTO oggetti VALUES (7, NULL, 'Spento', 0, 0);")
        XCTAssertFalse(solo.conOggetti)
        XCTAssertEqual(try solo.trovati("spe").oggetti, [])
    }
}
