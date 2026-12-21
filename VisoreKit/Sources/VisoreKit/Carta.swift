import Foundation

public struct Carta: Codable, Equatable {
    public var telefono: String
    public var archivio: String
    public var sale: String
    public var prova: String
    public var versioneFormato: Int
    public var stato: String
    public var quantiScatti: Int
    public var quantiVideo: Int
    public var dalGiorno: String
    public var alGiorno: String
    public var kdf: String
    public var n: Int
    public var r: Int
    public var p: Int
    public var blocco: Int
    public var cifra: String

    enum CodingKeys: String, CodingKey {
        case telefono, archivio, sale, prova, stato, kdf, n, r, p, blocco, cifra
        case versioneFormato = "versione_formato"
        case quantiScatti = "quanti_scatti"
        case quantiVideo = "quanti_video"
        case dalGiorno = "dal_giorno"
        case alGiorno = "al_giorno"
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        archivio = try c.decode(String.self, forKey: .archivio)
        sale = try c.decode(String.self, forKey: .sale)
        prova = try c.decode(String.self, forKey: .prova)
        versioneFormato = try c.decode(Int.self, forKey: .versioneFormato)
        stato = try c.decode(String.self, forKey: .stato)
        kdf = try c.decode(String.self, forKey: .kdf)
        n = try c.decode(Int.self, forKey: .n)
        r = try c.decode(Int.self, forKey: .r)
        p = try c.decode(Int.self, forKey: .p)
        blocco = try c.decode(Int.self, forKey: .blocco)
        cifra = try c.decode(String.self, forKey: .cifra)
        telefono = try c.decodeIfPresent(String.self, forKey: .telefono) ?? ""
        quantiScatti = try c.decodeIfPresent(Int.self, forKey: .quantiScatti) ?? 0
        quantiVideo = try c.decodeIfPresent(Int.self, forKey: .quantiVideo) ?? 0
        dalGiorno = try c.decodeIfPresent(String.self, forKey: .dalGiorno) ?? ""
        alGiorno = try c.decodeIfPresent(String.self, forKey: .alGiorno) ?? ""
    }

    public var completa: Bool { stato == "completo" }

    public static func leggi(cartella: URL) throws -> Carta {
        guard let dati = try? Data(contentsOf: cartella.appendingPathComponent("visore.json")),
              let carta = try? JSONDecoder().decode(Carta.self, from: dati)
        else { throw ErroreVisore.cartaRovinata }
        return carta
    }
}

public struct RiassuntoDellaCarta: Equatable {
    public var telefono: String
    public var quantiScatti: Int
    public var quantiVideo: Int
    public var dalGiorno: String
    public var alGiorno: String

    public init(carta: Carta, informazioni: [String: String]) {
        func testo(_ chiave: String, _ riserva: String) -> String {
            if let v = informazioni[chiave], !v.isEmpty { return v }
            return riserva
        }
        func numero(_ chiave: String, _ riserva: Int) -> Int {
            if let v = informazioni[chiave], let n = Int(v) { return n }
            return riserva
        }
        telefono = testo("telefono", carta.telefono)
        quantiScatti = numero("quanti_scatti", carta.quantiScatti)
        quantiVideo = numero("quanti_video", carta.quantiVideo)
        dalGiorno = testo("dal_giorno", carta.dalGiorno)
        alGiorno = testo("al_giorno", carta.alGiorno)
    }
}
