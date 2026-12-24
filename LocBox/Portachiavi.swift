import Foundation
import LocalAuthentication
import Security

enum Lettura {
    case password(String)
    case fallita
    case annullata
    case assente
}

enum Portachiavi {
    static let servizio = "visore.forziere"
    static let conto = "password"
    static let etichetta = Data("visore.forziere.chiave".utf8)
    static let algoritmo = SecKeyAlgorithm.eciesEncryptionCofactorVariableIVX963SHA256AESGCM
    static var chiusa: URL { Deposito.cartellaNascosta.appendingPathComponent("forziere.bin") }
    static let segnalibro = "visore.cartella"
    static let scritta = "visore.password.scritta"
    static let avvio = "visore.password.avvio"
    static let fallimenti = "visore.faceid.fallimenti"
    static let durata: TimeInterval = 7 * 24 * 60 * 60
    static let fallimentiMassimi = 5

    static var avvioDelTelefono: Date {
        var tempo = timeval()
        var misura = MemoryLayout<timeval>.size
        guard sysctlbyname("kern.boottime", &tempo, &misura, nil, 0) == 0, tempo.tv_sec > 0 else {
            return Date(timeIntervalSinceNow: -ProcessInfo.processInfo.systemUptime)
        }
        return Date(timeIntervalSince1970: TimeInterval(tempo.tv_sec) + TimeInterval(tempo.tv_usec) / 1_000_000)
    }

    static func salva(password: String, cartella: URL?) {
        dimenticaPassword()
        guard let controllo = SecAccessControlCreateWithFlags(
            nil, kSecAttrAccessibleWhenPasscodeSetThisDeviceOnly, [.privateKeyUsage, .biometryCurrentSet], nil) else { return }
        let attributi: [String: Any] = [
            kSecAttrKeyType as String: kSecAttrKeyTypeECSECPrimeRandom,
            kSecAttrKeySizeInBits as String: 256,
            kSecAttrTokenID as String: kSecAttrTokenIDSecureEnclave,
            kSecPrivateKeyAttrs as String: [
                kSecAttrIsPermanent as String: true,
                kSecAttrApplicationTag as String: etichetta,
                kSecAttrAccessControl as String: controllo,
            ] as [String: Any],
        ]
        guard let privata = SecKeyCreateRandomKey(attributi as CFDictionary, nil),
              let pubblica = SecKeyCopyPublicKey(privata),
              let chiuso = SecKeyCreateEncryptedData(pubblica, algoritmo, Data(password.utf8) as CFData, nil) as Data?
        else {
            SecItemDelete(chiave as CFDictionary)
            return
        }
        Deposito.prepara()
        do {
            try chiuso.write(to: chiusa, options: [.atomic, .completeFileProtection])
        } catch {
            SecItemDelete(chiave as CFDictionary)
            return
        }
        Deposito.fuoriDalBackup(chiusa)
        let d = UserDefaults.standard
        d.set(Date(), forKey: scritta)
        d.set(avvioDelTelefono, forKey: avvio)
        d.set(0, forKey: fallimenti)
        if let dati = try? cartella?.bookmarkData() {
            Privato.scrivi(segnalibro, [dati.base64EncodedString()])
        }
    }

    static var chiave: [String: Any] {
        [kSecClass as String: kSecClassKey,
         kSecAttrKeyClass as String: kSecAttrKeyClassPrivate,
         kSecAttrApplicationTag as String: etichetta]
    }

    static var base: [String: Any] {
        [kSecClass as String: kSecClassGenericPassword,
         kSecAttrService as String: servizio,
         kSecAttrAccount as String: conto]
    }

    static var c_e: Bool { UserDefaults.standard.object(forKey: scritta) != nil }

    static func scaduta(adesso: Date = Date(), avvioOra: Date = avvioDelTelefono) -> Bool {
        let d = UserDefaults.standard
        guard let quando = d.object(forKey: scritta) as? Date,
              let avvioAllora = d.object(forKey: avvio) as? Date else { return true }
        if adesso.timeIntervalSince(quando) >= durata || adesso < quando { return true }
        if abs(avvioOra.timeIntervalSince(avvioAllora)) > 120 { return true }
        return d.integer(forKey: fallimenti) >= fallimentiMassimi
    }

    static func cartella() -> URL? {
        guard let testo = Privato.leggi(segnalibro).first, let dati = Data(base64Encoded: testo) else { return nil }
        var vecchio = false
        return try? URL(resolvingBookmarkData: dati, bookmarkDataIsStale: &vecchio)
    }

    static func leggi() -> Lettura {
        guard !scaduta() else {
            dimenticaPassword()
            return .assente
        }
        let contesto = LAContext()
        contesto.localizedReason = "Apri l'archivio"
        contesto.localizedFallbackTitle = ""
        if !FileManager.default.fileExists(atPath: chiusa.path) {
            let vecchia = leggiNelPortachiavi(contesto)
            if case .password(let testo) = vecchia {
                let d = UserDefaults.standard
                let quando = d.object(forKey: scritta)
                let avvioAllora = d.object(forKey: avvio)
                salva(password: testo, cartella: cartella())
                if d.object(forKey: scritta) != nil {
                    d.set(quando, forKey: scritta)
                    d.set(avvioAllora, forKey: avvio)
                }
            }
            return vecchia
        }
        var domanda = chiave
        domanda[kSecReturnRef as String] = true
        domanda[kSecUseAuthenticationContext as String] = contesto
        var risultato: CFTypeRef?
        guard SecItemCopyMatching(domanda as CFDictionary, &risultato) == errSecSuccess,
              let trovata = risultato, CFGetTypeID(trovata) == SecKeyGetTypeID(),
              let chiuso = try? Data(contentsOf: chiusa) else {
            dimenticaPassword()
            return .assente
        }
        var guaio: Unmanaged<CFError>?
        if let aperto = SecKeyCreateDecryptedData(trovata as! SecKey, algoritmo, chiuso as CFData, &guaio) as Data? {
            guard let testo = String(data: aperto, encoding: .utf8) else {
                dimenticaPassword()
                return .assente
            }
            UserDefaults.standard.set(0, forKey: fallimenti)
            return .password(testo)
        }
        let codice = guaio.map { CFErrorGetCode($0.takeRetainedValue()) } ?? 0
        return esito(OSStatus(truncatingIfNeeded: codice))
    }

    static func leggiNelPortachiavi(_ contesto: LAContext) -> Lettura {
        var domanda = base
        domanda[kSecReturnData as String] = true
        domanda[kSecUseAuthenticationContext as String] = contesto
        var risultato: CFTypeRef?
        let codice = SecItemCopyMatching(domanda as CFDictionary, &risultato)
        guard codice == errSecSuccess else { return esito(codice) }
        guard let dati = risultato as? Data, let testo = String(data: dati, encoding: .utf8) else {
            dimenticaPassword()
            return .assente
        }
        UserDefaults.standard.set(0, forKey: fallimenti)
        return .password(testo)
    }

    static func esito(_ codice: OSStatus) -> Lettura {
        switch Int(codice) {
        case Int(errSecAuthFailed), LAError.authenticationFailed.rawValue:
            let d = UserDefaults.standard
            d.set(d.integer(forKey: fallimenti) + 1, forKey: fallimenti)
            if d.integer(forKey: fallimenti) >= fallimentiMassimi { dimenticaPassword() }
            return .fallita
        case Int(errSecUserCanceled), Int(errSecInteractionNotAllowed), LAError.userCancel.rawValue,
             LAError.systemCancel.rawValue, LAError.appCancel.rawValue:
            return .annullata
        default:
            dimenticaPassword()
            return .assente
        }
    }

    static func dimenticaPassword() {
        SecItemDelete(base as CFDictionary)
        SecItemDelete(chiave as CFDictionary)
        try? FileManager.default.removeItem(at: chiusa)
        let d = UserDefaults.standard
        d.removeObject(forKey: scritta)
        d.removeObject(forKey: avvio)
    }

    static func dimentica() {
        dimenticaPassword()
        Privato.scrivi(segnalibro, [])
        UserDefaults.standard.set(0, forKey: fallimenti)
    }
}
