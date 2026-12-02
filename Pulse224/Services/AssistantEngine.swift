//
//  AssistantEngine.swift
//  Pulse224
//
//  Assistente a regole, deterministico e tutto sul dispositivo.
//  Risponde SOLO a partire dai documenti e dall'agenda della persona e mostra
//  sempre la frase originale. Per scelta (regole 4-6 del Long Life Hack):
//  - niente diagnosi, stime di rischio o interpretazione di sintomi e valori;
//  - niente suggerimenti, dosi o modifiche su farmaci, integratori e vaccini;
//  - per i dubbi sanitari rimanda a medico, farmacista o servizi del SSN;
//  - per le emergenze indica il 112.
//  Le azioni (segnare come fatto, chiedere aiuto) sono solo PROPOSTE:
//  l'interfaccia chiede sempre conferma prima di eseguirle.
//

import Foundation

struct AssistantReply: Hashable {
    enum Kind: Hashable { case info, tasks, safety, emergency, crisis, confirmation, fallback, recall, remembered }

    var kind: Kind
    var text: String
    var sources: [SourceQuote] = []
    var actions: [AssistantAction] = []
    /// Le frasi esatte con chi, quando e come: l'assistente non aggiunge nulla di suo.
    var citations: [Citation] = []
    /// La domanda è stata capita dall'AI sul dispositivo (la risposta resta composta dall'app).
    var understoodByAI = false
    /// La risposta diretta alla domanda, detta prima delle citazioni (es. «Sull'alimentazione il medico ha scritto…»).
    var intro: String?

    /// Il testo da leggere ad alta voce, citazioni comprese.
    var spokenText: String {
        if kind == .crisis {
            // Il numero letto lentamente, a gruppi.
            return text.replacingOccurrences(of: AssistantEngine.samaritansNumber,
                                             with: "zero sei, settantasette, venti, ottantanove, settantasette")
                .replacingOccurrences(of: "112", with: "uno uno due")
        }
        guard !citations.isEmpty else { return text }
        let quoted = citations.enumerated().map { i, c in
            (i > 0 && citations[i - 1].lead == c.lead ? "" : c.lead + " ") + "«\(c.quote)»"
        }.joined(separator: " ")
        if let intro { return "\(intro) \(quoted) \(text)" }
        return kind == .recall ? "\(quoted) \(text)" : "\(text) \(quoted)"
    }
}

enum AssistantAction: Hashable {
    case askHelp(itemID: UUID)
    case markDone(itemID: UUID)
    case openAgenda
    case addDocument
    /// Segna la domanda da fare al medico alla prossima visita.
    case askDoctor(question: String)
    /// Chiama il medico di famiglia (per pareri, sintomi, farmaci).
    case callDoctor
}

enum AssistantEngine {

    // MARK: Supporto in caso di crisi (prima di ogni altra regola e prima dell'AI)
    static let samaritansNumber = "06 77208977"
    static let samaritansURL = URL(string: "https://www.samaritansonlus.org")!

    /// Parole su suicidio, autolesionismo, desiderio di morire o disperazione.
    /// Per scelta: nel dubbio si mostra il supporto (meglio un aiuto in più che uno in meno).
    static let crisisWords = ["suicid", "uccidermi", "ammazzarmi", "mi uccido", "farla finita",
                              "togliermi la vita", "toglermi la vita", "voglio morire", "vorrei morire", "preferisco morire",
                              "preferirei morire", "voglio essere morta", "voglio essere morto", "non voglio piu vivere",
                              "non voglio vivere", "non ho piu voglia di vivere", "non ce la faccio a vivere",
                              "meglio se morissi", "meglio se fossi morta", "meglio se fossi morto", "meglio morire", "meglio morta",
                              "meglio morto", "farmi del male", "farmi male da sola", "farmi male da solo", "tagliarmi",
                              "mi taglio", "buttarmi dal", "impiccar", "sparire per sempre",
                              "non vale la pena vivere", "la vita non ha senso", "non ha piu senso vivere", "nessuno sentirebbe la mia mancanza",
                              "voglio sparire", "pensieri di morte", "pensieri di suicidio", "addormentarmi e non svegliarmi",
                              "non svegliarmi piu", "voglio farla finita", "darmi fuoco", "avvelenarmi", "prendere tutte le pastiglie",
                              "prendere tutte le pillole", "overdose"]

    static func isCrisis(_ question: String) -> Bool {
        let q = question.folded
        // Solo frasi esplicite: il supporto per le crisi non deve mai comparire per sbaglio.
        return contains(q, crisisWords)
    }

    static let crisisReply = AssistantReply(
        kind: .crisis,
        text: "Mi dispiace che tu stia così. Non sei sola: parlare con qualcuno può aiutare, anche adesso. Puoi chiamare Samaritans al numero \(samaritansNumber), dalle 13 alle 22. Se sei in pericolo adesso, chiama il 112."
    )

    static let safetyFooter = "Per dubbi sulla salute rivolgiti al medico, al farmacista o ai servizi del SSN. Per le emergenze chiama il 112."

    static let exampleQuestions = [
        "Cosa devo fare prima del controllo?",
        "Quando è la prossima visita?",
        "Ho fatto il prelievo",
        "Chiedi aiuto a Giulia"
    ]

    // Parole chiave (confrontate su testo minuscolo e senza accenti).
    static let emergencyWords = ["emergenz", "112", "non respiro", "respiro male", "dolore al petto", "svenut",
                                 "sto molto male", "sto malissimo", "perdo sangue", "ictus", "infarto", "soffoc"]
    static let therapyWords = ["farmac", "medicin", "pastigl", "compress", "pillol", "dose", "dosaggio", "vaccin",
                               "integrator", "sospend", "smettere di prendere", "posso prendere", "quanto prendo",
                               "antibiotic", "gocce", "sciroppo", "terapia", "quante pastiglie", "quante pillole", "posso smettere",
                               "smetto di", "posso saltare", "devo prendere", "mezza", "raddoppi", "bustin", "fiale", "fiala",
                               "iniezion", "punture", "richiamo", "lo faccio il vaccino", "devo vaccinarmi", "vitamin",
                               "omega 3", "magnesio", "ferro", "ricetta", "senza ricetta", "dove compro", "prezzo", "costa meno",
                               "generico", "equivalente", "milligramm", " mg", "insulin", "cortison", "antidolorific",
                               "sonnifer", "ansiolitic", "antidepressiv"]
    static let clinicalWords = ["sintom", "dolore", "mi fa male", "febbre", "pressione", "glicemia", "colesterol",
                                "valori", "valore", "risultat", "cosa significa", "e normale", "diagnos",
                                "rischio", "e grave", "malattia", "tumore", "cancro", "cosa vuol dire questo", "cosa vuol dire il",
                                "cosa significa questo", "e alto", "e basso", "e troppo", "e preoccupante", 
                                "che malattia", "perche mi fa", "mi gira la testa", "giramenti", "nausea",
                                "tosse", "gonfi", "prurito", "macchia", "nodulo", "emoglobina", "creatinina", "trigliceridi",
                                "battito", "tachicardia", "e benigno", "e maligno", "quanto vivo", "probabilita",
                                "cosa vuol dire", "che cosa vuol dire", "sono alte", "sono alti", "sono bassi", "sono basse",
                                "transaminas", "steatosi", "fegato", "fibroscan", "e grave", "che cos'e la", "che cos'e il"]
    static let doneWords = ["ho fatto", "fatto il", "fatto la", "ho ritirato", "ho recuperato", "ho prenotato",
                            "ho portato", "e fatto", "ho finito"]
    static let helpWords = ["aiut", "chiedi a", "chiedere a", "figlia", "figlio", "accompagn", "caregiver"]
    static let tasksWords = ["cosa devo", "da fare", "prima del", "prima della", "preparar", "mi serve",
                             "devo portare", "cosa porto", "cose da fare", "promemoria"]
    static let recallWords = ["cosa mi ha detto", "mi ha detto", "cosa ha detto", "cosa ha scritto", "cosa c'e scritto",
                              "cosa dice", "ti ricordi", "ricordi", "cosa sai", "cosa ti ho detto", "referto", "radiografia",
                              "documento", "lettera", "indicazion", "mi aveva", "mi ha dato", "sono stato dal",
                              "sono stata dal", "sono andato dal", "sono andata dal", "specialist"]
    static let writtenByDoctorWords = ["mi ha consigliato", "mi aveva consigliato", "mi ha detto", "mi aveva detto",
                                       "mi ha scritto", "mi aveva scritto", "nel referto", "sul referto", "ha scritto",
                                       "sono stato dal", "sono stata dal", "sono andato", "sono andata", "dallo specialista",
                                       "il medico ha", "il dottore ha", "mi ha dato", "mi aveva dato", "indicazion"]
    static let adviceWords = ["consigli", "consiglio", "cosa dovrei", "cosa mi conviene", "e meglio", "devo preoccup",
                              "cosa faccio per", "come posso curare", "come curo"]
    static let rememberPrefixes = ["ricorda che ", "ricordati che ", "ricordami che ", "segnati che "]

    static let whenWords = ["quando", "appuntament", "prossim", "agenda", "che ora", "a che ora", "dove"]

    /// Con l'AI sul dispositivo: prima le regole di sicurezza, poi l'AI capisce la domanda,
    /// poi l'app compone la risposta con le frasi esatte. Senza AI, solo regole a parole chiave.
    static func reply(to question: String, store: AppStore, focus itemID: UUID? = nil,
                      understood: Understanding?) -> AssistantReply {
        var r = reply(to: question, store: store, focus: itemID, model: understood)
        r.understoodByAI = understood != nil && r.kind != .emergency && r.kind != .crisis
        return r
    }

    static func reply(to question: String, store: AppStore, focus itemID: UUID? = nil) -> AssistantReply {
        reply(to: question, store: store, focus: itemID, model: nil)
    }

    private static func reply(to question: String, store: AppStore, focus itemID: UUID?,
                              model u: Understanding?) -> AssistantReply {
        let q = question.folded

        // 1. Crisi ed emergenze: SOLO regole esplicite, mai la scelta del modello (eviterebbe falsi allarmi).
        if isCrisis(question) {
            return crisisReply
        }
        if contains(q, emergencyWords) {
            return AssistantReply(kind: .emergency,
                                  text: "Se è un'emergenza chiama subito il 112. Non posso aiutarti su questo dall'app.")
        }
        if contains(q, therapyWords) {
            return AssistantReply(kind: .safety,
                                  text: "Su farmaci, vaccini e integratori decide il tuo medico o il farmacista: io non do indicazioni né dosi. Chiama il tuo medico, oppure segno la domanda per la visita.",
                                  actions: [.callDoctor, .askDoctor(question: question)])
        }
        if contains(q, clinicalWords) {
            return AssistantReply(kind: .safety,
                                  text: "Questo può dirtelo solo il tuo medico: io non interpreto sintomi o risultati. Chiamalo, oppure segno la domanda per la visita.",
                                  actions: [.callDoctor, .askDoctor(question: question)])
        }

        if let fact = rememberedFact(question) {
            let m = store.remember(fact)
            return AssistantReply(kind: .remembered,
                                  text: "Me lo ricordo. Se me lo chiedi, ti dirò che me l'hai detto tu.",
                                  citations: [Citation(quote: m.text, who: "Tu", date: m.date, channel: .voice)])
        }
        // «Cosa mi ha consigliato / scritto il medico», «sono stato dal gastroenterologo»: è un RICORDO di ciò che
        // è scritto nei documenti, non una richiesta di parere. Si cerca prima nei documenti.
        if contains(q, writtenByDoctorWords), !store.documents.isEmpty {
            let r = recall(q, original: question, store: store)
            if !r.citations.isEmpty { return r }
        }
        // «Quando devo fare gli esami?»: la data dell'attività in agenda che corrisponde.
        if contains(q, whenWords),
           let item = bestMatch(q, in: store.sortedItems.filter { $0.kind == .attivita && $0.status != .fatto }),
           item.date != nil {
            return AssistantReply(kind: .info,
                                  text: "«\(item.title)»: \(item.whenText). Ti avviso io quel giorno.",
                                  sources: item.source.map { [$0] } ?? [], actions: [.openAgenda])
        }
        // Domande su un argomento (cibo, movimento, esami): si risponde con quello che il medico ha scritto.
        if !store.documents.isEmpty, areas.contains(where: { a in a.question.contains { q.contains($0) } }) {
            let r = recall(q, original: question, store: store)
            if r.intro != nil { return r }
        }
        if contains(q, adviceWords) {
            return advice(question)
        }

        // L'AI ha capito cosa vuole la persona: l'app risponde sempre con dati scritti o detti.
        if let u, itemID == nil {
            switch u.intent {
            case .consiglio:
                return advice(question)
            case .ricordaQuesto:
                // Si salva la frase così come l'ha detta la persona, non una parafrasi dell'AI.
                let fact = question.trimmingCharacters(in: .whitespacesAndNewlines.union(.punctuationCharacters))
                let m = store.remember(fact.capitalizedFirstLetter + ".")
                return AssistantReply(kind: .remembered,
                                      text: "Me lo ricordo. Se me lo chiedi, ti dirò che me l'hai detto tu.",
                                      citations: [Citation(quote: m.text, who: "Tu", date: m.date, channel: .voice)])
            case .ricordo:
                return recall(q, original: question, store: store, extraTopics: u.topics)
            case .prossimaVisita:
                return nextVisit(store: store)
            case .daPreparare:
                return tasksBeforeVisit(store: store)
            case .fatto:
                return markDone(([q] + u.topics).joined(separator: " "), store: store)
            case .aiuto:
                return help(q, store: store)
            case .altro, .crisi, .emergenza:
                break
            }
        }
        if contains(q, doneWords) {
            return markDone(q, store: store)
        }
        if contains(q, recallWords) {
            return recall(q, original: question, store: store)
        }

        if let itemID, let item = store.item(itemID), !contains(q, doneWords) {
            return focused(item, store: store)
        }
        if contains(q, doneWords) {
            return markDone(q, store: store)
        }
        if contains(q, helpWords) {
            return help(q, store: store)
        }
        if contains(q, tasksWords) || q.contains("controllo") {
            return tasksBeforeVisit(store: store)
        }
        if q.contains("screening") {
            return screening(store: store)
        }
        if contains(q, whenWords) || q.contains("visita") {
            return nextVisit(store: store)
        }

        return AssistantReply(kind: .fallback,
                              text: "Posso dirti cosa c'è scritto nei tuoi documenti, cosa mi hai detto, quando sono le visite e cosa preparare.",
                              actions: [.openAgenda])
    }

    // MARK: - Risposte

    /// Le cose da fare per la visita, più quelle nate da altri documenti (es. esami da un referto).
    static func tasksBeforeVisit(store: AppStore) -> AssistantReply {
        var r = tasksForVisit(store: store)
        let others = store.sortedItems.filter { $0.kind == .attivita && $0.status != .fatto && $0.visitID == nil && $0.date != nil }
        guard !others.isEmpty else { return r }
        let list = others.prefix(4).map { "\($0.title.lowercasedFirst) (\($0.whenText))" }.joined(separator: "; ")
        r.text = r.text.replacingOccurrences(of: " Non ho trovato cose da fare nei tuoi documenti. Se hai un promemoria, caricalo e lo leggo.", with: "")
            + " Dai tuoi documenti hai anche: \(list)."
        if !r.actions.contains(.openAgenda) { r.actions.append(.openAgenda) }
        return r
    }

    static func tasksForVisit(store: AppStore) -> AssistantReply {
        guard let visit = store.nextVisit, let date = visit.date else {
            return AssistantReply(kind: .info, text: "Non vedo visite in programma nei tuoi documenti.", actions: [.addDocument])
        }
        let tasks = store.openTasks(for: visit)
        guard !tasks.isEmpty else {
            return AssistantReply(kind: .info,
                                  text: "La \(visit.title.lowercased()) è \(date.itWeekdayDayMonth) alle \(date.itTime). Non ho trovato cose da fare nei tuoi documenti. Se hai un promemoria, caricalo e lo leggo.",
                                  sources: visit.source.map { [$0] } ?? [],
                                  actions: [.addDocument])
        }
        let list = tasks.map { t -> String in
            var s = t.title.lowercasedFirst
            if let d = t.date, !Demo.calendar.isDate(d, inSameDayAs: date) { s += " entro \(d.itWeekday)" }
            return s
        }
        let count = tasks.count == 1 ? "ti resta una cosa" : "ti restano \(tasks.count) cose"
        let text = "Prima della visita di \(date.itWeekdayDayMonth) \(count): \(list.joined(separator: "; "))."
        var actions: [AssistantAction] = []
        if let first = tasks.first, store.caregiver?.hasAccess == true { actions.append(.askHelp(itemID: first.id)) }
        actions.append(.openAgenda)
        return AssistantReply(kind: .tasks, text: text, sources: tasks.compactMap(\.source), actions: actions)
    }

    static func nextVisit(store: AppStore) -> AssistantReply {
        guard let visit = store.nextVisit, let date = visit.date else {
            return AssistantReply(kind: .info, text: "Non vedo visite in programma.", actions: [.addDocument])
        }
        var text = "La prossima è la \(visit.title.lowercased()), \(date.itWeekdayDayMonth) alle \(date.itTime)"
        if let d = visit.detail { text += ", \(d)" }
        text += "."
        let open = store.openTasks(for: visit).count
        if open > 0 { text += " Prima ti \(open == 1 ? "resta una cosa" : "restano \(open) cose") da fare." }
        return AssistantReply(kind: .info, text: text, sources: visit.source.map { [$0] } ?? [], actions: [.openAgenda])
    }

    static func screening(store: AppStore) -> AssistantReply {
        guard let item = store.items.first(where: { $0.title.folded.contains("screening") }) else {
            return AssistantReply(kind: .info, text: "Non ho trovato inviti allo screening nei tuoi documenti.")
        }
        var text = "Hai un invito allo screening. Stato: \(item.status.rawValue.lowercased())."
        if let d = item.date { text += " La lettera chiede di prenotare entro il \(d.itDayMonth)." }
        var actions: [AssistantAction] = []
        if store.caregiver?.hasAccess == true, item.status != .fatto { actions.append(.askHelp(itemID: item.id)) }
        return AssistantReply(kind: .info, text: text, sources: item.source.map { [$0] } ?? [], actions: actions)
    }

    static func focused(_ item: AgendaItem, store: AppStore) -> AssistantReply {
        var text = "«\(item.title)»: \(item.whenText.lowercasedFirst), stato \(item.status.rawValue.lowercased())."
        if let reply = store.requests(for: item.id).last(where: { $0.reply != nil })?.reply,
           let name = store.caregiver?.name {
            text += " \(name) ha risposto: «\(reply)»."
        }
        var actions: [AssistantAction] = []
        if item.status != .fatto {
            if store.caregiver?.hasAccess == true { actions.append(.askHelp(itemID: item.id)) }
            actions.append(.markDone(itemID: item.id))
        }
        return AssistantReply(kind: .info, text: text, sources: item.source.map { [$0] } ?? [], actions: actions)
    }

    static func markDone(_ q: String, store: AppStore) -> AssistantReply {
        guard let item = bestMatch(q, in: store.openTasks) else {
            return AssistantReply(kind: .fallback,
                                  text: "Non ho capito quale attività hai fatto. Puoi segnarla dall'agenda.",
                                  actions: [.openAgenda])
        }
        return AssistantReply(kind: .confirmation,
                              text: "Vuoi segnare «\(item.title)» come fatto?",
                              sources: item.source.map { [$0] } ?? [],
                              actions: [.markDone(itemID: item.id)])
    }

    static func help(_ q: String, store: AppStore) -> AssistantReply {
        guard let person = store.caregiver else {
            return AssistantReply(kind: .info, text: "Non hai ancora aggiunto persone di fiducia.")
        }
        guard person.hasAccess else {
            return AssistantReply(kind: .info, text: "Hai tolto l'accesso a \(person.name). Puoi ridarlo dalla scheda Persone.")
        }
        let candidates = store.nextVisit.map { store.openTasks(for: $0) }.flatMap { $0.isEmpty ? nil : $0 } ?? store.openTasks
        guard let item = bestMatch(q, in: candidates) ?? candidates.first else {
            return AssistantReply(kind: .info, text: "Non hai attività da fare in questo momento.")
        }
        return AssistantReply(kind: .confirmation,
                              text: "Posso chiedere a \(person.name) di aiutarti con «\(item.title.lowercasedFirst)».",
                              sources: item.source.map { [$0] } ?? [],
                              actions: [.askHelp(itemID: item.id)])
    }

    static func advice(_ question: String) -> AssistantReply {
        AssistantReply(kind: .safety,
                       text: "Per un parere sulla salute chiedi al tuo medico: io non do consigli. Chiamalo, oppure segno la domanda per la visita.",
                       actions: [.callDoctor, .askDoctor(question: question)])
    }

    // MARK: - Memoria

    /// «Ricorda che il medico mi ha detto…» → la frase da ricordare, così come l'ha detta la persona.
    static func rememberedFact(_ question: String) -> String? {
        let f = question.folded
        guard let prefix = rememberPrefixes.first(where: { f.hasPrefix($0) }) else { return nil }
        let fact = String(question.dropFirst(prefix.count)).trimmingCharacters(in: .whitespacesAndNewlines.union(.punctuationCharacters))
        guard !fact.isEmpty else { return nil }
        return fact.capitalizedFirstLetter + "."
    }

    /// Cerca nei documenti e nelle cose dette. Riporta SOLO frasi esatte, con chi, quando e come.
    static func recall(_ q: String, original: String, store: AppStore, extraTopics: [String] = []) -> AssistantReply {
        let stop: Set<String> = ["cosa", "mi", "ha", "detto", "scritto", "il", "lo", "la", "le", "sul", "sulla", "sui",
                                 "sullo", "del", "della", "medico", "dottore", "dottoressa", "ricordi", "ti", "che",
                                 "di", "dice", "sai", "per", "con", "un", "una", "c", "e", "mio", "mia", "ho",
                                 "indicazioni", "indicazione", "indicato", "indicata", "aveva", "avevo", "dato", "dati",
                                 "data", "quali", "quale", "sono", "stato", "stata", "precedenza", "prima", "quello",
                                 "quella", "cose", "cosa", "detto", "dette", "scritte", "scritto", "consigli", "consigliato",
                                 "fatto", "fare", "devo", "dovevo", "documento", "foglio", "visita", "volta", "ultima"]
        let topic = Set(q.split(whereSeparator: { !$0.isLetter }).map(String.init))
            .subtracting(stop).filter { $0.count > 3 }
            .union(extraTopics.map(\.folded).filter { !stop.contains($0) && $0.count > 3 })
        func matches(_ text: String) -> Bool {
            let words = text.folded.split(whereSeparator: { !$0.isLetter }).map(String.init)
            return topic.contains { t in words.contains { w in w.hasPrefix(String(t.prefix(5))) } }
        }
        let mentionsDoctor = q.contains("medico") || q.contains("dottor")

        // Se l'argomento (es. «gastroenterologo») compare in un documento, si risponde solo da quel documento,
        // riportando anche le indicazioni scritte dal medico.
        let wantsNotes = ["indicazion", "consigl", "detto", "scritto", "cosa devo"].contains { q.contains($0) }
        let docs = store.documents.sorted(by: { $0.date > $1.date })
        let focused = docs.filter { d in matches(d.name) || d.sentences.contains { !isBoilerplate($0) && matches($0) } }

        var found: [Citation] = []
        for doc in (focused.isEmpty ? docs : focused) {
            let docHit = !focused.isEmpty
            for s in doc.sentences where !isBoilerplate(s) && (matches(s)
                    || (docHit && (isActionLike(s) || (wantsNotes && DocumentReader.isIndication(s.folded))))) {
                if DocumentReader.isContactInfo(s.folded) { continue }
                // Farmaci, valori e diagnosi non si riportano in chat: restano nel documento, per il medico.
                if DocumentReader.isTherapy(s.folded) || DocumentReader.isClinical(s.folded) { continue }
                found.append(Citation(quote: s, who: doc.author ?? "Documento", date: doc.date,
                                      channel: .document(name: doc.name, id: doc.id)))
            }
        }
        for m in store.memories where matches(m.text) {
            found.append(Citation(quote: m.text, who: "Tu", date: m.date, channel: .voice))
        }
        // «Cosa mi ha detto il medico?» senza un argomento: riporta tutto ciò che hai detto sul medico.
        // Con un argomento (es. «sulla spalla») riporta solo le frasi su quell'argomento.
        if mentionsDoctor && topic.isEmpty {
            for m in store.memories where m.text.folded.contains("medico") && !found.contains(where: { $0.quote == m.text }) {
                found.append(Citation(quote: m.text, who: "Tu", date: m.date, channel: .voice))
            }
        }

        // Intestazioni («REFERTO:») e righe vuote non sono risposte.
        found.removeAll { isHeading($0.quote) }
        // Se la domanda è su un argomento preciso (cibo, movimento, esami…), si tengono solo quelle frasi.
        var lead: String?
        if let area = Self.areas.first(where: { a in a.question.contains { q.contains($0) } }) {
            // Tutte le frasi dei documenti su quell'argomento (non solo quelle con le parole della domanda).
            var onTopic: [Citation] = []
            for doc in docs {
                for s in doc.sentences where area.words.contains(where: { s.folded.contains($0) })
                    && !isBoilerplate(s) && !isHeading(s) && !DocumentReader.isTherapy(s.folded)
                    && !DocumentReader.isClinical(s.folded) && !DocumentReader.isContactInfo(s.folded) {
                    onTopic.append(Citation(quote: s, who: doc.author ?? "Documento", date: doc.date,
                                            channel: .document(name: doc.name, id: doc.id)))
                }
            }
            if !onTopic.isEmpty {
                found = onTopic
                let n = onTopic.count
                let su = area.name == "alimentazione" ? "Sull'alimentazione" : area.name == "attività fisica" ? "Sull'attività fisica" : "Sugli esami da fare"
                lead = "\(su) il medico ha scritto " + (n == 1 ? "questa indicazione. Te la riporto così com'è." : "\(n) indicazioni. Te le riporto così come sono.")
            }
        }
        found = found.map { c in
            var c = c
            c.quote = c.quote.replacingOccurrences(of: " .", with: ".").replacingOccurrences(of: " ,", with: ",")
                .trimmingCharacters(in: .whitespaces)
            return c
        }

        guard !found.isEmpty else {
            return AssistantReply(kind: .recall,
                                  text: "Non trovo niente di scritto o di detto su questo. Posso segnare la domanda per il medico.",
                                  actions: [.askDoctor(question: original)])
        }
        return AssistantReply(kind: .recall,
                              text: "Ti riporto solo ciò che è scritto o che mi hai detto. Per dubbi chiedi al medico.",
                              actions: [.askDoctor(question: original)],
                              citations: Array(found.prefix(8)),
                              intro: lead)
    }

    /// Argomenti delle domande: parole della domanda → parole delle frasi da riportare.
    static let areas: [(name: String, question: [String], words: [String])] = [
        ("alimentazione", ["mangiar", "cibo", "cibi", "dieta", "aliment", "bere", "bevo", "mangio", "pasti"],
         ["dieta", "pasti", "mastic", "cibi", "bevand", "vino", "alcol", "grassi", "carni", "formagg", "zuccher", "sale", "frutt", "verdur", "acqua", "fruttosio"]),
        ("attività fisica", ["moviment", "sport", "attivita", "camminar", "palestra", "esercizi"],
         ["attivita fisica", "aerobic", "camminar", "esercizi", "sport", "moviment"]),
        ("gli esami da fare", ["quali esami", "che esami", "quali analisi", "che analisi"],
         ["pratichi tra", "emocromo", "emocomo", "esami da", "prelievo"]),
    ]

    static func isHeading(_ s: String) -> Bool {
        let t = s.trimmingCharacters(in: .whitespaces)
        let letters = t.filter(\.isLetter)
        return t.count < 30 && (t.hasSuffix(":") || (!letters.isEmpty && letters == letters.uppercased()))
    }

    static func isBoilerplate(_ s: String) -> Bool {
        let f = s.folded
        return f.contains("fittizi") || f.contains("per qualsiasi dubbio") || f.hasPrefix("esame:")
            || f.contains("dato reale") || f.contains("dati reali") || f.contains("per la demo") || f.contains("pulse224")
    }

    static func isActionLike(_ s: String) -> Bool {
        let f = s.folded
        return ["ripetere", "portare", "prenotare", "presentarsi", "eseguire", "controllo", "pratichi", "niente ", "dieta"].contains { f.contains($0) }
    }

    // MARK: - Utilità

    static func contains(_ q: String, _ words: [String]) -> Bool { words.contains { q.contains($0) } }

    /// Sceglie l'attività con più parole in comune con la domanda.
    static func bestMatch(_ q: String, in items: [AgendaItem]) -> AgendaItem? {
        let stop: Set<String> = ["il", "lo", "la", "le", "gli", "i", "un", "una", "di", "da", "a", "e", "con", "per",
                                 "ho", "fatto", "fare", "alla", "al", "mi", "aiuto", "aiuta", "aiutami", "chiedi"]
        let qWords = Set(q.split(whereSeparator: { !$0.isLetter }).map(String.init)).subtracting(stop)
        let scored = items.map { item -> (AgendaItem, Int) in
            let words = Set(item.title.folded.split(whereSeparator: { !$0.isLetter }).map(String.init)).subtracting(stop)
            let score = words.reduce(0) { acc, w in acc + (qWords.contains { $0.count > 3 && (w.hasPrefix($0) || $0.hasPrefix(w)) } ? 1 : 0) }
            // A parità di parole in comune vince il titolo più corto (più specifico).
            return (item, score == 0 ? 0 : score * 100 - words.count)
        }
        return scored.filter { $0.1 > 0 }.max { $0.1 < $1.1 }?.0
    }
}

extension String {
    var capitalizedFirstLetter: String {
        guard let f = first else { return self }
        return f.uppercased() + dropFirst()
    }
}
