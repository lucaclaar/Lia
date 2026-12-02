//
//  Models.swift
//  Pulse224
//
//  Tutti i dati dell'app sono FITTIZI (regola 8 del Long Life Hack).
//

import Foundation

/// Stato di una riga dell'agenda. Sempre mostrato con parole, non solo col colore.
enum ItemStatus: String, CaseIterable, Hashable, Codable {
    case daFare = "Da fare"
    case fatto = "Fatto"
    case nonConfermato = "Non confermato"
}

/// La frase originale di un documento da cui nasce un'attività.
struct SourceQuote: Hashable, Codable {
    var documentID: UUID
    var documentName: String
    var text: String
}

struct AgendaItem: Identifiable, Hashable, Codable {
    enum Kind: String, Hashable, Codable { case visita, attivita }

    let id: UUID
    var kind: Kind
    var title: String
    var detail: String?
    var date: Date?
    var hasTime: Bool
    var status: ItemStatus
    var source: SourceQuote?
    /// La visita a cui l'attività si riferisce (es. «portare il referto alla visita»).
    var visitID: UUID?
    var sharedWithCaregiver: Bool

    init(id: UUID = UUID(), kind: Kind, title: String, detail: String? = nil, date: Date?,
         hasTime: Bool = false, status: ItemStatus, source: SourceQuote? = nil,
         visitID: UUID? = nil, sharedWithCaregiver: Bool = false) {
        self.id = id
        self.kind = kind
        self.title = title
        self.detail = detail
        self.date = date
        self.hasTime = hasTime
        self.status = status
        self.source = source
        self.visitID = visitID
        self.sharedWithCaregiver = sharedWithCaregiver
    }
}

struct HealthDocument: Identifiable, Hashable, Codable {
    let id: UUID
    var name: String
    var kind: String
    var date: Date
    var sentences: [String]
    var isSynthetic: Bool
    /// Chi ha scritto il documento (es. «Dott. Rossi»), se indicato.
    var author: String?

    init(id: UUID = UUID(), name: String, kind: String, date: Date, sentences: [String],
         isSynthetic: Bool = true, author: String? = nil) {
        self.id = id
        self.name = name
        self.kind = kind
        self.date = date
        self.sentences = sentences
        self.isSynthetic = isSynthetic
        self.author = author
    }
}

/// Un'attività proposta dalla lettura di un documento, da confermare dalla persona.
struct TaskProposal: Identifiable, Hashable {
    enum Decision: Hashable { case pending, added, dismissed }

    let id = UUID()
    var quote: String
    var title: String
    var dueDate: Date?
    var hasTime: Bool = false
    var decision: Decision = .pending
}

struct TrustedPerson: Identifiable, Hashable {
    let id: UUID
    var name: String
    var relation: String
    var hasAccess: Bool

    init(id: UUID = UUID(), name: String, relation: String, hasAccess: Bool = true) {
        self.id = id
        self.name = name
        self.relation = relation
        self.hasAccess = hasAccess
    }
}

struct HelpRequest: Identifiable, Hashable {
    let id = UUID()
    var itemID: UUID
    var personID: UUID
    var message: String
    var createdAt: Date
    var reply: String?
    var repliedAt: Date?
}

/// Una cosa che la persona ha detto all'assistente («Il medico mi ha detto di…»).
/// Resta solo su questo iPhone. L'assistente la ripete citando quando gliel'hai detta.
struct Memory: Identifiable, Hashable, Codable {
    let id: UUID
    var text: String
    var date: Date

    init(id: UUID = UUID(), text: String, date: Date) {
        self.id = id
        self.text = text
        self.date = date
    }
}

/// Una domanda da fare al medico alla prossima visita: l'assistente non risponde nel merito.
struct DoctorQuestion: Identifiable, Hashable, Codable {
    let id: UUID
    var text: String
    var date: Date

    init(id: UUID = UUID(), text: String, date: Date) {
        self.id = id
        self.text = text
        self.date = date
    }
}

/// Da dove viene un'informazione: sempre chi, quando e come.
struct Citation: Hashable {
    enum Channel: Hashable {
        case document(name: String, id: UUID)
        case voice
    }

    var quote: String
    /// «Dott. Rossi», «Tu».
    var who: String
    var date: Date
    var channel: Channel

    /// «Dott. Rossi · Referto RX · 15 mar 2022» oppure «Detto da te · 28 nov, a voce»
    var caption: String {
        switch channel {
        case .document(let name, _): who.hasPrefix("Dott") ? "\(who) · \(name) · \(date.itShort)" : "\(name) · \(date.itShort)"
        case .voice: "Detto da te · \(date.itDayMonth), a voce"
        }
    }

    /// Frase d'apertura parlata: «Il 15 marzo 2022 il dott. Rossi ha scritto:»
    var lead: String {
        switch channel {
        case .document(let name, _):
            who.hasPrefix("Dott")
                ? "Il \(date.itDayMonthYear) il \(who.lowercasedFirst) ha scritto:"
                : "Nel documento «\(name)» del \(date.itDayMonthYear) c'è scritto:"
        case .voice: "Il \(date.itDayMonth) mi hai detto:"
        }
    }
}

/// Cosa riceve il caregiver. Ogni voce la decide la persona; niente documenti, referti o chat.
struct CaregiverSharing: Hashable, Codable {
    var visits = true
    var tasks = true
    var alertIfNotBooked = true
}

/// Chi sta usando l'app (demo: un solo telefono, si passa dall'una all'altra).
enum AppRole: String, Codable, Hashable, CaseIterable {
    case paziente, caregiver
}

/// Un evento tra paziente e caregiver: accessi, risposte, cose fatte. Solo logistica, mai dati clinici.
struct ActivityEvent: Identifiable, Hashable {
    let id = UUID()
    var text: String
    var icon: String
    var date: Date
    /// A chi è destinato l'avviso.
    var recipient: AppRole
}
