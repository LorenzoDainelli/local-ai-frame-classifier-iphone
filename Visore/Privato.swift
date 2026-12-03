import Foundation
import VisoreKit

enum Privato {
    private static let lucchetto = NSLock()
    private static var tutto: [String: [String]]?

    static var file: URL { Deposito.cartellaNascosta.appendingPathComponent("privato.json") }

    static func leggi(_ chiave: String) -> [String] {
        lucchetto.lock()
        defer { lucchetto.unlock() }
        guard var dentro = carica() else { return dalleImpostazioni(chiave) ?? [] }
        if dentro[chiave] == nil, let vecchio = dalleImpostazioni(chiave) {
            dentro[chiave] = vecchio
            salva(dentro)
            UserDefaults.standard.removeObject(forKey: chiave)
        }
        return dentro[chiave] ?? []
    }

    static func scrivi(_ chiave: String, _ valori: [String]) {
        lucchetto.lock()
        defer { lucchetto.unlock() }
        guard var dentro = carica() else { return }
        if valori.isEmpty { dentro.removeValue(forKey: chiave) } else { dentro[chiave] = valori }
        salva(dentro)
        UserDefaults.standard.removeObject(forKey: chiave)
    }

    static func ripulisciLeImpostazioni() {
        let d = UserDefaults.standard
        for chiave in d.dictionaryRepresentation().keys where [Recenti.chiave, Portachiavi.segnalibro].contains(chiave)
            || chiave.hasPrefix(NodiDelCuore.prefisso) {
            _ = leggi(chiave)
        }
    }

    private static func dalleImpostazioni(_ chiave: String) -> [String]? {
        let d = UserDefaults.standard
        if let elenco = d.stringArray(forKey: chiave) { return elenco }
        if let testo = d.string(forKey: chiave) { return testo.isEmpty ? [] : [testo] }
        if let dati = d.data(forKey: chiave) { return [dati.base64EncodedString()] }
        return nil
    }

    private static func carica() -> [String: [String]]? {
        if let tutto { return tutto }
        guard FileManager.default.fileExists(atPath: file.path) else {
            tutto = [:]
            return [:]
        }
        guard let dati = try? Data(contentsOf: file),
              let letto = try? JSONDecoder().decode([String: [String]].self, from: dati) else { return nil }
        tutto = letto
        return letto
    }

    private static func salva(_ dentro: [String: [String]]) {
        tutto = dentro
        Deposito.prepara()
        guard let dati = try? JSONEncoder().encode(dentro) else { return }
        try? dati.write(to: file, options: [.atomic, .completeFileProtection])
        Deposito.fuoriDalBackup(file)
    }
}

enum NodiDelCuore {
    static let prefisso = NodiColCuore.chiave(archivio: "")

    static func leggi(archivio: String) -> String {
        Privato.leggi(NodiColCuore.chiave(archivio: archivio)).joined(separator: ",")
    }

    static func scrivi(_ testo: String, archivio: String) {
        Privato.scrivi(NodiColCuore.chiave(archivio: archivio), testo.isEmpty ? [] : [testo])
    }
}
