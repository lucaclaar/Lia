//
//  AppStore.swift
//  Pulse224
//
//  Stato condiviso dall'interfaccia e dai comandi vocali (speaker di casa).
//

import Foundation
import Observation

@Observable
final class AppStore {
    static let shared = AppStore(defaults: .standard)

    private struct DemoAgenda: Codable {
        let documents: [HealthDocument]
        let items: [AgendaItem]
    }

    private static let demoAgendaKey = "demoAgenda.v2"
    private let defaults: UserDefaults?

    var documents: [HealthDocument] = []
    var items: [AgendaItem] = []
    var people: [TrustedPerson] = []
    var requests: [HelpRequest] = []
    /// Cose dette all'assistente: restano su questo iPhone.
    var memories: [Memory] = [] { didSet { saveLocal(memories, Self.memoriesKey) } }
    /// Domande da fare al medico alla prossima visita.
    var doctorQuestions: [DoctorQuestion] = [] { didSet { saveLocal(doctorQuestions, Self.questionsKey) } }
    /// Cosa riceve il caregiver (deciso dalla persona).
    var sharing = CaregiverSharing() { didSet { saveLocal(sharing, Self.sharingKey) } }
    /// Demo: il caregiver ha accettato l'invito nella sua app.
    var caregiverAccepted = false
    /// Demo: le risposte del caregiver alle visite («Ci sono», «Non posso»).
    var caregiverResponses: [UUID: String] = [:]
    /// Demo: cosa succede tra Anna e Giulia (accessi, risposte, richieste). Mostrato in entrambe le app.
    var activity: [ActivityEvent] = []
    /// Ultimo accesso di ciascuno, per far vedere all'altra persona che l'app è stata aperta.
    /// L'ultimo documento caricato (per la risposta in chat dopo un allegato).
    var lastImport: (id: UUID, at: Date)?
    var lastSeen: [AppRole: Date] = [:] {
        didSet { for (k, v) in lastSeen { defaults?.set(v, forKey: "lastSeen.\(k.rawValue)") } }
    }

    private static let memoriesKey = "memories.v2"
    private static let questionsKey = "doctorQuestions.v1"
    private static let sharingKey = "sharing.v1"
    private static let caregiverAccessKey = "caregiverAccess.v1"
    private static let caregiverNotificationsKey = "caregiverNotifications.v1"

    // Impostazioni
    var speakReplies: Bool {
        didSet { defaults?.set(speakReplies, forKey: Self.speakRepliesKey) }
    }
    var caregiverNotifications: Bool {
        didSet { defaults?.set(caregiverNotifications, forKey: Self.caregiverNotificationsKey) }
    }

    /// Speaker di casa collegato: se scollegato, i comandi vocali non leggono nulla.
    var speakerLinked: Bool {
        didSet { defaults?.set(speakerLinked, forKey: Self.speakerLinkedKey) }
    }
    /// Speaker condiviso con altre persone: legge solo un avviso neutro, i dettagli restano nell'app.
    var speakerShared: Bool {
        didSet { defaults?.set(speakerShared, forKey: Self.speakerSharedKey) }
    }
    private static let speakerLinkedKey = "speakerLinked"
    private static let speakerSharedKey = "speakerShared"
    private static let speakRepliesKey = "speakReplies"

    init(seed: Demo.Seed? = nil, defaults: UserDefaults? = nil) {
        self.defaults = defaults
        speakerLinked = defaults?.object(forKey: Self.speakerLinkedKey) as? Bool ?? false
        speakerShared = defaults?.object(forKey: Self.speakerSharedKey) as? Bool ?? true
        speakReplies = defaults?.object(forKey: Self.speakRepliesKey) as? Bool ?? true
        caregiverNotifications = defaults?.object(forKey: Self.caregiverNotificationsKey) as? Bool ?? true
        var initial = seed ?? Demo.seed()
        if let data = defaults?.data(forKey: Self.demoAgendaKey),
           let saved = try? JSONDecoder().decode(DemoAgenda.self, from: data) {
            initial.documents = saved.documents
            initial.items = saved.items
        }
        load(initial)
        if let access = defaults?.object(forKey: Self.caregiverAccessKey) as? Bool, !people.isEmpty {
            people[0].hasAccess = access
        }
        memories = Self.loadLocal(defaults, Self.memoriesKey) ?? initial.memories
        doctorQuestions = Self.loadLocal(defaults, Self.questionsKey) ?? []
        sharing = Self.loadLocal(defaults, Self.sharingKey) ?? CaregiverSharing()
        for role in AppRole.allCases {
            if let d = defaults?.object(forKey: "lastSeen.\(role.rawValue)") as? Date { lastSeen[role] = d }
        }
    }

    private func saveLocal<T: Encodable>(_ value: T, _ key: String) {
        guard let defaults, let data = try? JSONEncoder().encode(value) else { return }
        defaults.set(data, forKey: key)
    }

    private static func loadLocal<T: Decodable>(_ defaults: UserDefaults?, _ key: String) -> T? {
        guard let data = defaults?.data(forKey: key) else { return nil }
        return try? JSONDecoder().decode(T.self, from: data)
    }

    func reset() {
        let seed = Demo.seed()
        load(seed)
        memories = seed.memories
        doctorQuestions = []
        sharing = CaregiverSharing()
        caregiverAccepted = false
        caregiverResponses = [:]
        activity = []
        lastSeen = [:]
        for role in AppRole.allCases { defaults?.removeObject(forKey: "lastSeen.\(role.rawValue)") }
        defaults?.removeObject(forKey: Self.demoAgendaKey)
        defaults?.removeObject(forKey: Self.caregiverAccessKey)
        speakerLinked = false
        speakerShared = true
        speakReplies = true
        caregiverNotifications = true
        if defaults != nil { LocalReminders.clearDemoNotifications() }
    }

    private func load(_ seed: Demo.Seed) {
        documents = seed.documents
        items = seed.items
        people = seed.people
        requests = []
    }

    /// Lo speaker legge ad alta voce solo i dati dei documenti integrati nella demo.
    var speakerAgenda: AppStore {
        let agenda = demoAgenda
        return AppStore(seed: Demo.Seed(documents: agenda.documents, items: agenda.items, people: []))
    }

    private var demoAgenda: DemoAgenda {
        let demoDocuments = documents.filter(\.isSynthetic)
        let demoIDs = Set(demoDocuments.map(\.id))
        let demoItems = items.filter { item in
            item.source.map { demoIDs.contains($0.documentID) } ?? false
        }
        return DemoAgenda(documents: demoDocuments, items: demoItems)
    }

    private func saveDemoAgenda() {
        guard let defaults, let data = try? JSONEncoder().encode(demoAgenda) else { return }
        defaults.set(data, forKey: Self.demoAgendaKey)
    }

    // MARK: - Letture

    var caregiver: TrustedPerson? { people.first }

    var sortedItems: [AgendaItem] {
        items.sorted { a, b in
            switch (a.date, b.date) {
            case let (x?, y?): return x < y
            case (nil, _?): return false
            case (_?, nil): return true
            case (nil, nil): return a.title < b.title
            }
        }
    }

    func item(_ id: UUID) -> AgendaItem? { items.first { $0.id == id } }
    func person(_ id: UUID) -> TrustedPerson? { people.first { $0.id == id } }
    func document(_ id: UUID) -> HealthDocument? { documents.first { $0.id == id } }

    func isSynthetic(_ item: AgendaItem) -> Bool {
        item.source.flatMap { document($0.documentID)?.isSynthetic } ?? false
    }

    /// La prossima visita non ancora fatta.
    var nextVisit: AgendaItem? {
        sortedItems.first { $0.kind == .visita && $0.status != .fatto }
    }

    /// Le attività ancora da fare collegate a una visita.
    func openTasks(for visit: AgendaItem) -> [AgendaItem] {
        sortedItems.filter { $0.visitID == visit.id && $0.kind == .attivita && $0.status != .fatto }
    }

    var openTasks: [AgendaItem] {
        sortedItems.filter { $0.kind == .attivita && $0.status != .fatto }
    }

    func requests(for itemID: UUID) -> [HelpRequest] {
        requests.filter { $0.itemID == itemID }
    }

    /// L'ultima risposta arrivata da una persona di fiducia.
    var latestReply: HelpRequest? {
        requests.filter { $0.reply != nil }.max { ($0.repliedAt ?? .distantPast) < ($1.repliedAt ?? .distantPast) }
    }

    // MARK: - Documenti

    /// Aggiunge un documento letto e restituisce le attività proposte (da confermare).
    @discardableResult
    func addDocument(name: String, analysis: DocumentAnalysis, isSynthetic: Bool) -> HealthDocument {
        if let existing = documents.first(where: {
            $0.isSynthetic == isSynthetic && $0.name == name && $0.sentences == analysis.sentences
        }) {
            return existing
        }
        let doc = HealthDocument(name: name, kind: analysis.kind, date: analysis.documentDate ?? .now,
                                 sentences: analysis.sentences, isSynthetic: isSynthetic)
        documents.insert(doc, at: 0)
        if doc.isSynthetic { saveDemoAgenda() }
        return doc
    }

    /// Trasforma una proposta confermata dalla persona in un'attività dell'agenda.
    /// Carica un documento e organizza tutto da solo: la visita in agenda e ogni cosa da fare
    /// nel suo giorno (senza data scritta: il giorno prima della visita). I promemoria seguono l'agenda.
    @discardableResult
    func importDocument(_ analysis: DocumentAnalysis, doc: HealthDocument) -> [AgendaItem] {
        lastImport = (doc.id, Date.now)
        ensureVisit(from: analysis, doc: doc)
        for p in analysis.proposals { accept(p, from: doc, visitDate: analysis.visitDate) }
        return items.filter { $0.source?.documentID == doc.id }
    }

    func removeItem(_ id: UUID) {
        items.removeAll { $0.id == id }
        saveDemoAgenda()
    }

    func accept(_ proposal: TaskProposal, from doc: HealthDocument, visitDate: Date?) {
        guard !hasAccepted(proposal, from: doc) else { return }
        let visit = visitDate.flatMap { date in items.first { $0.kind == .visita && $0.date == date } }
        // Criterio: data scritta nella frase; altrimenti il giorno prima della visita, la mattina.
        let dayBefore = visit?.date.flatMap { d in
            Calendar.current.date(byAdding: .day, value: -1, to: Calendar.current.startOfDay(for: d))
        }.map { max($0, Calendar.current.startOfDay(for: .now)) }
        // Le cose da fare all'arrivo vanno il giorno stesso della visita.
        let onVisitDay = ["arriv", "il giorno della visita", "in sala d'attesa", "all'accettazione"]
            .contains { proposal.quote.folded.contains($0) }
        let item = AgendaItem(
            kind: .attivita,
            title: proposal.title,
            date: proposal.dueDate ?? (onVisitDay ? visit?.date : dayBefore),
            hasTime: proposal.dueDate == nil ? false : proposal.hasTime,
            status: .daFare,
            source: SourceQuote(documentID: doc.id, documentName: doc.name, text: proposal.quote),
            visitID: visit?.id
        )
        items.append(item)
        if doc.isSynthetic { saveDemoAgenda() }
    }

    func hasAccepted(_ proposal: TaskProposal, from doc: HealthDocument) -> Bool {
        items.contains {
            $0.kind == .attivita && $0.source?.documentID == doc.id && $0.source?.text == proposal.quote
        }
    }

    func hasVisit(from analysis: DocumentAnalysis) -> Bool {
        guard let date = analysis.visitDate else { return false }
        return items.contains {
            $0.kind == .visita && $0.date == date && $0.title.folded == (analysis.visitTitle ?? "Visita").folded
        }
    }

    /// La visita entra in agenda dopo la conferma della persona.
    func ensureVisit(from analysis: DocumentAnalysis, doc: HealthDocument) {
        guard let date = analysis.visitDate, let quote = analysis.visitQuote, !hasVisit(from: analysis) else { return }
        let visit = AgendaItem(kind: .visita, title: analysis.visitTitle ?? "Visita", date: date,
                               hasTime: analysis.visitHasTime, status: .daFare,
                               source: SourceQuote(documentID: doc.id, documentName: doc.name, text: quote))
        items.append(visit)
        for i in items.indices where items[i].kind == .attivita && items[i].source?.documentID == doc.id && items[i].visitID == nil {
            items[i].visitID = visit.id
            if items[i].date == nil {
                items[i].date = visit.date
                items[i].hasTime = visit.hasTime
            }
        }
        if doc.isSynthetic { saveDemoAgenda() }
    }

    // MARK: - Azioni (sempre dopo conferma della persona)

    func setStatus(_ status: ItemStatus, for id: UUID) {
        guard let i = items.firstIndex(where: { $0.id == id }), items[i].status != status else { return }
        items[i].status = status
        saveDemoAgenda()
        if status == .fatto, isSynthetic(items[i]), caregiver?.hasAccess == true, sharing.tasks || items[i].sharedWithCaregiver {
            log("\(Demo.patientName) ha fatto: \(items[i].title.lowercasedFirst)", icon: "checkmark.circle.fill", to: .caregiver)
        }
    }

    // MARK: - Tra Anna e Giulia (demo su un solo telefono)

    /// Registra un evento e manda una notifica all'altra persona.
    func log(_ text: String, icon: String, to role: AppRole) {
        activity.insert(ActivityEvent(text: text, icon: icon, date: .now, recipient: role), at: 0)
        if defaults != nil, role == .paziente || caregiverNotifications { LocalReminders.notify(role: role) }
    }

    func markSeen(_ role: AppRole) {
        let previous = lastSeen[role]
        lastSeen[role] = .now
        // Un accesso nuovo (non a ogni cambio di schermata) avvisa l'altra persona.
        if previous == nil || Date.now.timeIntervalSince(previous!) > 600, role == .caregiver, caregiverAccepted {
            activity.insert(ActivityEvent(text: "\(caregiver?.name ?? "Giulia") ha aperto Lia", icon: "eye.fill",
                                          date: .now, recipient: .paziente), at: 0)
        }
    }

    /// Giulia risponde a una visita («Ci sono», «Non posso»): Anna riceve una notifica.
    func caregiverRespond(to visitID: UUID, _ text: String) {
        caregiverResponses[visitID] = text
        let name = caregiver?.name ?? "Giulia"
        let when = item(visitID)?.date.map { " \($0.itWeekdayDayMonth)" } ?? ""
        log(text == "Ci sono" ? "\(name) ti accompagna alla visita\(when)" : "\(name) non può accompagnarti alla visita\(when)",
            icon: text == "Ci sono" ? "car.fill" : "xmark.circle", to: .paziente)
    }

    func setShared(_ shared: Bool, for id: UUID) {
        guard let i = items.firstIndex(where: { $0.id == id }) else { return }
        items[i].sharedWithCaregiver = shared
        saveDemoAgenda()
    }

    @discardableResult
    func sendHelpRequest(for itemID: UUID, to personID: UUID) -> HelpRequest? {
        guard let item = item(itemID), isSynthetic(item), let person = person(personID), person.hasAccess else { return nil }
        if let pending = requests.first(where: { $0.itemID == itemID && $0.personID == personID && $0.reply == nil }) {
            return pending
        }
        setShared(true, for: itemID)
        var message = "Mi aiuti con: \(item.title.lowercasedFirst)?"
        if let d = item.date { message += " (entro \(d.itDayMonth))" }
        let req = HelpRequest(itemID: itemID, personID: personID, message: message, createdAt: .now)
        requests.append(req)
        log("\(Demo.patientName) ti chiede: \(message.lowercasedFirst)", icon: "hand.raised.fill", to: .caregiver)
        return req
    }

    func reply(to requestID: UUID, text: String) {
        guard caregiver?.hasAccess == true,
              let i = requests.firstIndex(where: { $0.id == requestID && $0.reply == nil }) else { return }
        requests[i].reply = text
        requests[i].repliedAt = .now
        log("\(caregiver?.name ?? "Giulia") ha risposto: «\(text)»", icon: "bubble.left.fill", to: .paziente)
    }

    // MARK: - Memoria e domande per il medico

    func remember(_ text: String) -> Memory {
        let m = Memory(text: text, date: .now)
        memories.append(m)
        return m
    }

    func addDoctorQuestion(_ text: String) {
        guard !doctorQuestions.contains(where: { $0.text.folded == text.folded }) else { return }
        doctorQuestions.append(DoctorQuestion(text: text, date: .now))
    }

    func removeDoctorQuestion(_ id: UUID) {
        doctorQuestions.removeAll { $0.id == id }
    }

    // MARK: - Caregiver

    /// Cosa vede il caregiver, secondo le scelte della persona. Mai documenti né frasi dei referti.
    var caregiverVisits: [AgendaItem] {
        guard caregiver?.hasAccess == true, sharing.visits else { return [] }
        return sortedItems.filter { $0.kind == .visita && $0.status != .fatto && isSynthetic($0) }
    }

    var caregiverTasks: [AgendaItem] {
        guard caregiver?.hasAccess == true, sharing.tasks else { return [] }
        return sortedItems.filter { $0.kind == .attivita && ($0.visitID != nil || $0.sharedWithCaregiver) && isSynthetic($0) }
    }

    /// Inviti non ancora prenotati: il caregiver riceve solo «non ha ancora prenotato» e la scadenza.
    var caregiverAlerts: [AgendaItem] {
        guard caregiver?.hasAccess == true, sharing.alertIfNotBooked else { return [] }
        return sortedItems.filter { $0.status == .nonConfermato && isSynthetic($0) }
    }

    func setAccess(_ hasAccess: Bool, for personID: UUID) {
        guard let i = people.firstIndex(where: { $0.id == personID }) else { return }
        people[i].hasAccess = hasAccess
        defaults?.set(hasAccess, forKey: Self.caregiverAccessKey)
        if !hasAccess {
            requests.removeAll { $0.personID == personID && $0.reply == nil }
            activity.removeAll { $0.recipient == .caregiver }
            for index in items.indices { items[index].sharedWithCaregiver = false }
            saveDemoAgenda()
        }
    }
}

extension String {
    var lowercasedFirst: String {
        guard let f = first else { return self }
        return f.lowercased() + dropFirst()
    }

    /// Minuscolo e senza accenti, per confronti robusti.
    var folded: String {
        folding(options: [.caseInsensitive, .diacriticInsensitive], locale: Locale(identifier: "it_IT")).lowercased()
    }
}

extension Date {
    private static var italianStyle: Date.FormatStyle {
        Date.FormatStyle(locale: Locale(identifier: "it_IT"), calendar: Demo.calendar,
                         timeZone: Demo.calendar.timeZone)
    }

    /// «venerdì 4 dicembre»
    var itWeekdayDayMonth: String {
        formatted(Self.italianStyle.weekday(.wide).day().month(.wide))
    }

    /// «15 marzo 2022»
    var itDayMonthYear: String {
        formatted(Self.italianStyle.day().month(.wide).year())
    }

    /// «4 dicembre»
    var itDayMonth: String {
        formatted(Self.italianStyle.day().month(.wide))
    }

    /// «10:30»
    var itTime: String {
        formatted(Self.italianStyle.hour(.twoDigits(amPM: .omitted)).minute(.twoDigits))
    }

    /// «4 dic 2026»
    var itShort: String {
        formatted(Self.italianStyle.day().month(.abbreviated).year())
    }

    /// «venerdì»
    var itWeekday: String {
        formatted(Self.italianStyle.weekday(.wide))
    }
}

extension AgendaItem {
    /// «venerdì 4 dicembre, 10:30» oppure «Senza data»
    var whenText: String {
        guard let date else { return "Senza data" }
        return hasTime ? "\(date.itWeekdayDayMonth), \(date.itTime)" : date.itWeekdayDayMonth
    }
}
