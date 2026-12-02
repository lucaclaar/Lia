//
//  DocumentAI.swift
//  Lia
//
//  Dalla foto di un foglio alle cose da fare, TUTTO SUL DISPOSITIVO:
//  1. Vision legge il testo della foto (ScanReader);
//  2. Foundation Models (SystemLanguageModel.default, mai il cloud) capisce il foglio:
//     che tipo di documento è, quale frase fissa l'appuntamento, quali frasi sono cose da fare;
//  3. l'app tiene SOLO frasi che esistono davvero nel testo e ne ricava le date con le regole.
//  Il modello sceglie e titola le frasi: non può inventare date, cose da fare o consigli.
//  Le frasi su farmaci e terapie restano fuori. Se il modello non c'è, si usano le regole.
//

import Foundation
import FoundationModels

@Generable(description: "Cosa c'è scritto in un foglio sanitario fotografato (promemoria, invito, prenotazione, referto).")
struct SheetExtraction {
    @Guide(description: "Tipo di documento.", .anyOf(["Promemoria visita", "Invito", "Prenotazione", "Referto", "Lettera", "Documento"]))
    var tipo: String

    @Guide(description: "La frase del testo, copiata parola per parola, che indica data e ora dell'appuntamento o della visita. Vuota se non c'è.")
    var fraseAppuntamento: String

    @Guide(description: "Nome breve dell'appuntamento, es. «Visita di controllo», «Screening del colon-retto». Vuoto se non c'è.")
    var nomeAppuntamento: String

    @Guide(description: "Solo le azioni concrete che la persona deve fare (esami, controlli da prenotare, documenti da portare). Niente farmaci, terapie, valori, diagnosi, indirizzi o numeri di telefono.", .maximumCount(6))
    var coseDaFare: [SheetTask]
}

@Generable
struct SheetTask {
    @Guide(description: "La frase del testo copiata parola per parola.")
    var frase: String
    @Guide(description: "Titolo breve all'infinito, massimo 6 parole, es. «Portare l'impegnativa», «Fare il prelievo», «Prenotare il controllo».")
    var titolo: String
    @Guide(description: "Fra quanti giorni da oggi va fatta, ragionando sul testo: «tra 8 settimane» = 56; un controllo che segue gli esami va qualche giorno dopo gli esami; se il testo non dice nulla, 7.", .range(0...365))
    var traGiorni: Int
}

@MainActor
enum DocumentAI {
    private static let instructions = """
    Leggi il testo di un foglio sanitario fotografato e trova appuntamenti e cose pratiche da fare.
    Regole fisse:
    1. Copia le frasi ESATTAMENTE come sono nel testo, senza cambiarle.
    2. Non inventare nulla che non sia scritto.
    3. Non fare diagnosi, non interpretare valori, non dare consigli.
    4. Escludi farmaci, dosi, integratori, vaccini e terapie.
    5. Il testo può venire da una foto: può avere errori di lettura, ignorali.
    6. Valori di esami, dati clinici e diagnosi NON sono cose da fare: ignorali.
    7. Sono cose da fare: esami o controlli da prenotare o rifare (anche «tra 8 settimane»), documenti da portare, visite.
    8. NON sono cose da fare: indirizzi, telefoni, email, siti, intestazioni, nomi della struttura, consigli su dieta e stile di vita.
    9. Per ogni cosa da fare ragiona su QUANDO farla e indica i giorni da oggi. Meglio poche cose utili che molte.
    """

    static var isAvailable: Bool { SystemLanguageModel.default.isAvailable }

    /// Analisi con l'AI sul dispositivo. `nil` se il modello non c'è o non risponde in tempo.
    static func analyze(_ text: String, timeout: Duration = .seconds(20)) async -> DocumentAnalysis? {
        guard isAvailable else { return nil }
        let session = LanguageModelSession(model: .default, instructions: instructions)
        let prompt = "Testo del foglio:\n\"\"\"\n\(text.prefix(3500))\n\"\"\""

        let extraction: SheetExtraction? = await withTaskGroup(of: SheetExtraction?.self) { group in
            group.addTask { @MainActor in
                do {
                    let r = try await session.respond(to: prompt, generating: SheetExtraction.self,
                                                      options: GenerationOptions(samplingMode: .greedy))
                    return r.content
                } catch {
                    #if DEBUG
                    print("[LiaDocAI] errore: \(error)")
                    #endif
                    return nil
                }
            }
            group.addTask {
                try? await Task.sleep(for: timeout)
                return nil
            }
            let first = await group.next() ?? nil
            group.cancelAll()
            return first
        }
        guard let extraction else { return nil }
        return build(from: extraction, text: text)
    }

    /// Tiene solo ciò che è scritto davvero: ogni frase deve trovarsi nel testo letto.
    static func build(from e: SheetExtraction, text: String) -> DocumentAnalysis {
        let rules = DocumentReader.analyze(text)
        var a = DocumentAnalysis(kind: e.tipo.isEmpty ? rules.kind : e.tipo, documentDate: .now,
                                 sentences: rules.sentences, proposals: [])
        a.skippedTherapySentences = rules.skippedTherapySentences
        a.notes = rules.notes
        a.extractedByAI = true

        // Appuntamento: la frase deve esistere e contenere una data leggibile.
        if let quote = original(of: e.fraseAppuntamento, in: rules.sentences),
           let found = DocumentReader.firstDate(in: quote) {
            a.visitDate = found.date
            a.visitHasTime = found.hasTime
            a.visitQuote = quote
            a.visitTitle = e.nomeAppuntamento.isEmpty ? "Visita" : e.nomeAppuntamento
        } else {
            a.visitDate = rules.visitDate
            a.visitHasTime = rules.visitHasTime
            a.visitQuote = rules.visitQuote
            a.visitTitle = rules.visitTitle
        }

        var seen = Set<String>()
        for t in e.coseDaFare {
            guard let quote = original(of: t.frase, in: rules.sentences),
                  quote != a.visitQuote,
                  !DocumentReader.isTherapy(quote.folded),
                  !DocumentReader.isClinical(quote.folded),
                  !DocumentReader.isContactInfo(quote.folded),
                  !rules.notes.contains(quote),
                  seen.insert(quote).inserted else { continue }
            let found = DocumentReader.firstDate(in: quote)
            // Se la regola ha già costruito questa attività (es. elenco di esami con la data), vale quella.
            if let ruled = rules.proposals.first(where: { $0.quote != quote && $0.quote.hasPrefix(quote) }) {
                if !a.proposals.contains(where: { $0.quote == ruled.quote }) { a.proposals.append(ruled) }
                continue
            }
            let title = t.titolo.trimmingCharacters(in: .whitespacesAndNewlines)
            a.proposals.append(TaskProposal(quote: quote,
                                            title: title.isEmpty || DocumentReader.isTherapy(title.folded) ? DocumentReader.title(for: quote) : title,
                                            dueDate: found?.date ?? DocumentReader.relativeDate(in: quote.folded)
                                                ?? (a.visitDate == nil ? Calendar.current.date(byAdding: .day, value: max(0, min(365, t.traGiorni)), to: Calendar.current.startOfDay(for: .now)) : nil),
                                            hasTime: found?.hasTime ?? false))
        }
        // Quello che le regole trovano con certezza non si perde.
        for p in rules.proposals where !a.proposals.contains(where: { $0.quote == p.quote }) {
            a.proposals.append(p)
        }
        return a
    }

    /// La frase originale del testo che corrisponde a quella citata dal modello (tollera piccole differenze).
    static func original(of quote: String, in sentences: [String]) -> String? {
        let q = normalized(quote)
        guard q.count > 8 else { return nil }
        if let exact = sentences.first(where: { normalized($0) == q }) { return exact }
        return sentences.first { s in
            let n = normalized(s)
            return n.contains(q) || (q.contains(n) && n.count > 12)
        }
    }

    private static func normalized(_ s: String) -> String {
        s.folded.filter { $0.isLetter || $0.isNumber }
    }
}
