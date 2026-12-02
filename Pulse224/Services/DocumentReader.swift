//
//  DocumentReader.swift
//  Pulse224
//
//  Legge il testo di un PDF (PDFKit, tutto sul dispositivo) e propone attività
//  partendo dalle frasi originali. Non interpreta valori clinici e non trasforma
//  in attività le indicazioni su farmaci, dosi o vaccini: quelle restano al medico.
//

import Foundation
import ImageIO
import PDFKit

struct DocumentAnalysis {
    var kind: String
    var documentDate: Date?
    var sentences: [String]
    var proposals: [TaskProposal]
    var visitDate: Date?
    var visitHasTime = false
    var visitTitle: String?
    var visitQuote: String?
    /// Frasi su farmaci/terapie lasciate fuori di proposito.
    var skippedTherapySentences: [String] = []
    /// Estratto con Foundation Models sul dispositivo (le frasi sono comunque quelle originali).
    var extractedByAI = false
    /// Indicazioni scritte dal medico (alimentazione, movimento…): riportate tali e quali, mai interpretate.
    var notes: [String] = []
}

enum DocumentReader {

    enum ReadError: LocalizedError {
        case unreadable, noText
        var errorDescription: String? {
            switch self {
            case .unreadable: "Non riesco ad aprire questo file. Prova con un altro PDF."
            case .noText: "Il PDF non contiene testo leggibile. Prova a caricare una foto della pagina."
            }
        }
    }

    static func text(fromPDF url: URL) throws -> String {
        guard let pdf = PDFDocument(url: url) else { throw ReadError.unreadable }
        let text = (pdf.string ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { throw ReadError.noText }
        return text
    }

    static var samplePDFURL: URL? {
        Bundle.main.url(forResource: Demo.samplePDFName, withExtension: "pdf")
    }

    static func image(from data: Data) -> CGImage? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil) else { return nil }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: 4096
        ]
        return CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary)
    }

    static func displayName(for url: URL) -> String {
        let base = url.deletingPathExtension().lastPathComponent
            .replacingOccurrences(of: "_", with: " ")
            .replacingOccurrences(of: "-", with: " ")
        return base.prefix(1).uppercased() + base.dropFirst()
    }

    // MARK: - Analisi

    static func analyze(_ text: String) -> DocumentAnalysis {
        let sentences = splitSentences(text)
        let lower = text.folded
        let kind: String
        if lower.contains("visita specialistica") { kind = "Referto di visita specialistica" }
        else if lower.contains("invito") || lower.contains("la invita") { kind = "Invito" }
        else if lower.contains("promemoria") { kind = "Promemoria visita" }
        else if lower.contains("prenotazione") { kind = "Prenotazione" }
        else if lower.contains("referto") && !lower.contains("portare il referto") { kind = "Referto" }
        else { kind = "Documento" }

        var analysis = DocumentAnalysis(kind: kind, documentDate: .now, sentences: sentences, proposals: [])

        var skipBullets = false
        for (index, s) in sentences.enumerated() {
            let f = s.folded
            // Elenco puntato sotto un'intestazione già usata (es. gli esami da rifare): fa parte di quella.
            if isBullet(s) {
                if skipBullets { continue }
            } else {
                skipBullets = false
            }
            // Dati clinici, valori, diagnosi, indirizzi e contatti: non diventano mai attività.
            if isClinical(f) || isContactInfo(f) { continue }
            if isTherapy(f) {
                analysis.skippedTherapySentences.append(s)
                continue
            }
            let found = firstDate(in: s)

            // La frase che fissa la visita: non è un'attività, è l'appuntamento.
            if f.contains("visita") && (f.contains("fissata") || f.contains("prenotata") || f.contains("prevista")), let found {
                analysis.visitDate = found.date
                analysis.visitHasTime = found.hasTime
                analysis.visitQuote = s
                analysis.visitTitle = f.contains("controllo") ? "Visita di controllo" : "Visita"
                continue
            }

            // «Pratichi tra 8 settimane:» + elenco: un solo promemoria con la data calcolata dal giorno del caricamento.
            if let rel = relativeDate(in: f), s.hasSuffix(":") {
                let bullets = sentences[(index + 1)...].prefix { isBullet($0) }
                let quote = ([s] + bullets).joined(separator: " ")
                analysis.proposals.append(TaskProposal(quote: quote, title: listTitle(for: quote),
                                                       dueDate: rel, hasTime: false))
                skipBullets = true
                continue
            }

            if isIndication(f) {
                analysis.notes.append(s)
                continue
            }

            if f.hasPrefix("sotto controllo") {
                let who = s.dropFirst("sotto controllo".count).trimmingCharacters(in: .whitespaces.union(.punctuationCharacters))
                analysis.proposals.append(TaskProposal(quote: s, title: who.isEmpty ? "Prenotare la visita di controllo" : "Prenotare il controllo \(who)",
                                                       dueDate: nil, hasTime: false))
                continue
            }

            guard isActionable(f), !isConditional(f) else { continue }

            analysis.proposals.append(TaskProposal(quote: s, title: title(for: s),
                                                   dueDate: found?.date ?? relativeDate(in: f), hasTime: found?.hasTime ?? false))
        }

        assignDates(&analysis)

        // Il promemoria del digiuno va con il prelievo, non con la visita.
        if let prelievoDate = analysis.proposals.first(where: { $0.title == "Fare il prelievo" })?.dueDate {
            for i in analysis.proposals.indices where analysis.proposals[i].dueDate == nil
                && analysis.proposals[i].quote.folded.contains("digiuno") {
                analysis.proposals[i].dueDate = prelievoDate
            }
        }
        return analysis
    }

    static func splitSentences(_ text: String) -> [String] {
        // Unisce le righe spezzate a metà frase (tipico dei PDF), poi divide per punteggiatura.
        let lines = text.components(separatedBy: .newlines)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
        var blocks: [String] = []
        for line in lines {
            if let last = blocks.last, let lastChar = last.last, !".!?:".contains(lastChar),
               let firstChar = line.first, firstChar != "•",
               firstChar.isLowercase || firstChar.isNumber || "(,-–/".contains(lastChar) {
                blocks[blocks.count - 1] = last + " " + line
            } else {
                blocks.append(line)
            }
        }
        var out: [String] = []
        for block in blocks {
            var current = ""
            let chars = Array(block)
            for (i, c) in chars.enumerated() {
                current.append(c)
                let next = i + 1 < chars.count ? chars[i + 1] : " "
                // Non spezzare sugli orari tipo 10.30 o sui numeri.
                if ".!?".contains(c), next == " " {
                    out.append(current.trimmingCharacters(in: .whitespaces))
                    current = ""
                }
            }
            let rest = current.trimmingCharacters(in: .whitespaces)
            if !rest.isEmpty { out.append(rest) }
        }
        return out
    }

    private static let actionWords = ["portare", "recuperare", "ritirare", "prenotare", "presentarsi",
                                      "eseguito", "eseguire", "effettuare", "chiamare", "digiuno",
                                      "ricordarsi", "occorre", "bisogna", "e necessario", "e richiesto"]
    private static let therapyWords = ["farmac", "medicin", "compress", "pastigl", "dose", "dosaggio",
                                       "terapia", "vaccin", "integrator", " mg", "gocce", "bustin", "sp. ", "fiala", "cerott"]

    static func isActionable(_ f: String) -> Bool { actionWords.contains { f.contains($0) } }
    /// Indirizzi, telefoni, email, siti, intestazioni: non sono cose da fare.
    static func isContactInfo(_ f: String) -> Bool {
        f.contains("+39") || f.contains("@") || f.contains("www.") || f.contains(".it") || f.contains(".com")
            || f.hasPrefix("via ") || f.contains(" via ") && f.range(of: #"\d{5}"#, options: .regularExpression) != nil
            || f.range(of: #"\b0\d{1,3}[ .]?\d{5,8}\b"#, options: .regularExpression) != nil && !f.contains("chiamare")
            || f.hasPrefix("tel") || f.hasPrefix("fax") || f.hasPrefix("struttura:") || f.hasPrefix("paziente:")
    }

    /// Ogni attività ha un giorno. Senza data scritta:
    /// - se c'è una visita, il giorno prima (lo decide poi l'agenda);
    /// - un controllo da prenotare va dopo gli esami da rifare (una settimana dopo), così si porta l'esito;
    /// - altrimenti entro una settimana da oggi.
    static func assignDates(_ a: inout DocumentAnalysis) {
        guard a.visitDate == nil else { return }
        let cal = Calendar.current
        let today = cal.startOfDay(for: .now)
        let latest = a.proposals.compactMap(\.dueDate).max()
        for i in a.proposals.indices where a.proposals[i].dueDate == nil {
            let f = a.proposals[i].title.folded
            if f.contains("controllo"), let latest {
                a.proposals[i].dueDate = cal.date(byAdding: .day, value: 7, to: latest)
            } else {
                a.proposals[i].dueDate = cal.date(byAdding: .day, value: 7, to: today)
            }
        }
    }

    static func isBullet(_ s: String) -> Bool { s.hasPrefix("•") || s.hasPrefix("- ") || s.hasPrefix("– ") }

    /// Righe di dati clinici, esami già fatti, diagnosi: l'app non le usa e non le spiega.
    static func isClinical(_ f: String) -> Bool {
        let labels = ["dati clinici", "sesso:", "allergie", "anamnesi", "comorbidita", "motivo di presentazione",
                      "esami di laboratorio del", "e.o.", "esame obiettivo", "fibroscan", "orientamento diagnostico",
                      "diagnosi", "al controllo ecografico", "codice paziente", "codice referto", "valutazione:",
                      "tipo esame", "data esame", "data di nascita", "eta:", "nome:", "terapia in atto"]
        return labels.contains { f.hasPrefix($0) || f.contains($0 + ":") || f.contains($0 + " :") }
    }

    /// Indicazioni sullo stile di vita scritte dal medico: si riportano tali e quali.
    static func isIndication(_ f: String) -> Bool {
        f.hasPrefix("niente ") || f.hasPrefix("evitare") || f.hasPrefix("dieta") || f.contains("attivita fisica")
            || f.hasPrefix("masticare") || f.hasPrefix("distribuit") || f.hasPrefix("bere ") || f.contains("camminare")
    }

    /// «tra 8 settimane», «entro 10 giorni», «fra 2 mesi»: data a partire da oggi.
    static func relativeDate(in f: String, from start: Date = .now) -> Date? {
        let pattern = #"(?:tra|fra|entro)\s+(\d{1,3})\s+(giorn|settiman|mes)"#
        guard let re = try? NSRegularExpression(pattern: pattern),
              let m = re.firstMatch(in: f, range: NSRange(f.startIndex..., in: f)),
              let nr = Range(m.range(at: 1), in: f), let n = Int(f[nr]),
              let ur = Range(m.range(at: 2), in: f) else { return nil }
        let cal = Calendar.current
        let day = cal.startOfDay(for: start)
        switch f[ur] {
        case "giorn": return cal.date(byAdding: .day, value: n, to: day)
        case "settiman": return cal.date(byAdding: .day, value: n * 7, to: day)
        default: return cal.date(byAdding: .month, value: n, to: day)
        }
    }

    /// Titolo per un elenco di esami da rifare.
    static func listTitle(for quote: String) -> String {
        let f = quote.folded
        let blood = ["emocromo", "emocomo", "transaminasi", "colesterolo", "glicemia", "trigliceridi", "hbsag", "coagulazione"]
        if blood.contains(where: { f.contains($0) }) { return "Fare gli esami del sangue indicati dal medico" }
        if f.contains("ecograf") { return "Fare l'ecografia indicata dal medico" }
        return "Fare gli esami indicati dal medico"
    }
    static func isTherapy(_ f: String) -> Bool { therapyWords.contains { f.contains($0) } }
    static func isConditional(_ f: String) -> Bool {
        f.hasPrefix("se ") || f.hasPrefix("in caso") || f.hasPrefix("per spostare") || f.hasPrefix("per disdire")
    }

    /// Titolo breve e concreto per l'attività. Le regole coprono i casi del prototipo;
    /// negli altri casi si usa la frase originale accorciata.
    static func title(for sentence: String) -> String {
        let f = sentence.folded
        if f.contains("referto") && (f.contains("portare") || f.contains("recuperare") || f.contains("ritirare")) {
            return "Recuperare il referto e portarlo alla visita"
        }
        if f.contains("digiuno") { return "Ricordare il digiuno indicato per il prelievo" }
        if f.contains("prelievo") { return "Fare il prelievo" }
        if f.contains("presentarsi"), let m = f.range(of: #"(\d+) minuti prima"#, options: .regularExpression) {
            let minutes = f[m].split(separator: " ").first.map(String.init) ?? ""
            return "Arrivare \(minutes) minuti prima" + (f.contains("tessera sanitaria") ? " con la tessera sanitaria" : "")
        }
        if f.contains("tessera sanitaria") { return "Portare la tessera sanitaria" }
        if f.contains("prenot") && f.contains("screening") { return "Prenotare lo screening" }
        if f.contains("prenot") { return "Prenotare l'appuntamento" }
        let trimmed = sentence.trimmingCharacters(in: CharacterSet(charactersIn: ". "))
        return trimmed.count > 70 ? String(trimmed.prefix(67)) + "…" : trimmed
    }

    // MARK: - Date in italiano («4 dicembre 2026 alle ore 10:30»)

    private static let months = ["gennaio", "febbraio", "marzo", "aprile", "maggio", "giugno", "luglio",
                                 "agosto", "settembre", "ottobre", "novembre", "dicembre"]

    static func firstDate(in sentence: String) -> (date: Date, hasTime: Bool)? {
        let pattern = #"(\d{1,2})\s+(gennaio|febbraio|marzo|aprile|maggio|giugno|luglio|agosto|settembre|ottobre|novembre|dicembre)(?:\s+(\d{4}))?(?:[^\d]{0,12}?(\d{1,2})[:.](\d{2}))?"#
        guard let re = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else { return nil }
        let ns = sentence as NSString
        guard let m = re.firstMatch(in: sentence, range: NSRange(location: 0, length: ns.length)) else { return nil }
        func group(_ i: Int) -> String? {
            let r = m.range(at: i)
            return r.location == NSNotFound ? nil : ns.substring(with: r)
        }
        guard let day = group(1).flatMap(Int.init),
              let monthName = group(2)?.lowercased(),
              let monthIndex = months.firstIndex(of: monthName) else { return nil }
        let year = group(3).flatMap(Int.init) ?? Demo.calendar.component(.year, from: .now)
        if let h = group(4).flatMap(Int.init), let min = group(5).flatMap(Int.init) {
            return (Demo.date(year, monthIndex + 1, day, h, min), true)
        }
        return (Demo.date(year, monthIndex + 1, day), false)
    }
}
