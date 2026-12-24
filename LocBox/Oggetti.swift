import SwiftUI
import LocBoxKit

enum Oggetti {
    static let simbolo = "cube"

    static func aggiungi(_ id: Int64, a filtro: inout Filtro) {
        if !filtro.oggetti.contains(id) { filtro.oggetti.append(id) }
    }
}

struct SceltaOggetto: View {
    let pacchetto: Pacchetto
    let genitore: Oggetto?
    let scelti: Set<Int64>
    let annulla: () -> Void
    let scegli: (Oggetto) -> Void
    @State private var oggetti: [Ramo] = []

    struct Ramo: Identifiable {
        let oggetto: Oggetto
        let figli: Bool
        var id: Int64 { oggetto.id }
    }

    var body: some View {
        List {
            if let genitore {
                Button {
                    scegli(genitore)
                } label: {
                    VoceScelta(nome: "Tutto «\(genitore.nome)»", quanti: genitore.quantiColRamo, simbolo: "checkmark.circle")
                }
                .disabled(scelti.contains(genitore.id))
                .listRowBackground(Tinta.fondo)
            }
            ForEach(oggetti) { voce in
                let oggetto = voce.oggetto
                Group {
                    if voce.figli {
                        NavigationLink {
                            SceltaOggetto(pacchetto: pacchetto, genitore: oggetto, scelti: scelti, annulla: annulla,
                                          scegli: scegli)
                        } label: {
                            VoceScelta(nome: oggetto.nome, quanti: oggetto.quantiColRamo)
                        }
                    } else {
                        Button {
                            scegli(oggetto)
                        } label: {
                            VoceScelta(nome: oggetto.nome, quanti: oggetto.quantiColRamo)
                        }
                        .disabled(scelti.contains(oggetto.id))
                    }
                }
                .listRowBackground(Tinta.fondo)
            }
        }
        .scrollContentBackground(.hidden)
        .background(Tinta.superficie)
        .navigationTitle(genitore?.nome ?? "Oggetto")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { Button("Annulla") { annulla() } }
        .onAppear {
            guard oggetti.isEmpty else { return }
            oggetti = ((try? pacchetto.archivio.oggettiConFigli(figliDi: genitore?.id)) ?? [])
                .map { Ramo(oggetto: $0.oggetto, figli: $0.figli) }
        }
    }
}

struct OggettoVista: View {
    let pacchetto: Pacchetto
    let oggetto: Oggetto

    var body: some View {
        GrigliaGiorni(pacchetto: pacchetto, filtro: Filtro(oggetti: [oggetto.id]), titolo: oggetto.nome,
                      sottotitolo: Testi.foto(oggetto.quantiColRamo))
    }
}
