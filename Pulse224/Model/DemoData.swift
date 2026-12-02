//
//  DemoData.swift
//  Pulse224
//
//  Profilo, documenti e appuntamenti INVENTATI per la demo.
//  Nessun dato sanitario reale, nessun marchio, nessun nome commerciale di farmaci.
//

import Foundation

enum Demo {
    static let calendar: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.locale = Locale(identifier: "it_IT")
        c.timeZone = TimeZone(identifier: "Europe/Rome") ?? .current
        return c
    }()

    static func date(_ y: Int, _ m: Int, _ d: Int, _ h: Int = 9, _ min: Int = 0) -> Date {
        calendar.date(from: DateComponents(year: y, month: m, day: d, hour: h, minute: min)) ?? .now
    }

    static let patientName = "Anna"
    static let patientFullName = "Anna Rossi"
    /// Medico di famiglia (fittizio). Nella demo la chiamata è simulata.
    static let doctorName = "Dott.ssa Bianchi"
    /// Età del profilo fittizio, usata solo per mostrare i programmi pubblici della sua fascia.
    static let patientAge = 67

    /// Nome del documento di esempio incluso nell'app (PDF fittizio, letto con PDFKit).
    static let samplePDFName = "promemoria_visita_controllo"

    /// Testo del documento di esempio. Lo stesso testo è nel PDF in `DemoDocs/`.
    static let sampleDocumentText = """
    PROMEMORIA VISITA DI CONTROLLO
    Documento fittizio creato per la demo di Lia. Nessun dato reale.
    Paziente: Anna Rossi (profilo fittizio)
    Struttura: Casa della Comunità Demo, Via degli Esempi 1, Roma
    La visita di controllo è fissata per venerdì 4 dicembre 2026 alle ore 10:30.
    Il medico ha indicato di portare il referto dell'ecografia alla visita.
    Il prelievo va eseguito entro giovedì 3 dicembre 2026 presso il punto prelievi.
    Per il prelievo è richiesto il digiuno dalla sera precedente, come indicato dal medico.
    Si raccomanda di presentarsi 15 minuti prima con la tessera sanitaria.
    Per spostare l'appuntamento chiamare il CUP Demo al numero 06 0000 0000.
    """

    struct Seed {
        var documents: [HealthDocument]
        var items: [AgendaItem]
        var people: [TrustedPerson]
        var memories: [Memory] = []
    }

    static func seed() -> Seed {
        let bookingSentence = "La visita di controllo è prenotata per venerdì 4 dicembre 2026 alle ore 10:30."
        let booking = HealthDocument(
            name: "Conferma prenotazione visita",
            kind: "Prenotazione",
            date: date(2026, 11, 20),
            sentences: [
                "Conferma di prenotazione (documento fittizio).",
                bookingSentence,
                "Luogo: Casa della Comunità Demo, piano terra.",
                "Per disdire o spostare l'appuntamento chiamare il CUP Demo."
            ]
        )

        let xraySentence = "Ripetere la radiografia tra 12 mesi."
        let xray = HealthDocument(
            name: "Referto RX ginocchio",
            kind: "Referto",
            date: date(2022, 3, 15),
            sentences: [
                "Referto fittizio creato per la demo. Nessun dato reale.",
                "Esame: radiografia del ginocchio destro.",
                xraySentence,
                "Per qualsiasi dubbio rivolgersi al medico di famiglia."
            ],
            author: "Dott. Rossi"
        )

        let screeningSentence = "Per prenotare, chiami il CUP Demo entro il 15 dicembre 2026."
        let invite = HealthDocument(
            name: "Invito allo screening di prevenzione",
            kind: "Invito",
            date: date(2026, 11, 25),
            sentences: [
                "Gentile Anna Rossi, la Regione Demo la invita allo screening del colon-retto previsto per la sua fascia d'età (lettera fittizia).",
                "Lo screening è gratuito e fa parte del programma pubblico di prevenzione.",
                screeningSentence,
                "Per qualsiasi dubbio può rivolgersi al suo medico di famiglia."
            ]
        )

        let visit = AgendaItem(
            kind: .visita,
            title: "Visita di controllo",
            detail: "Casa della Comunità Demo · piano terra",
            date: date(2026, 12, 4, 10, 30),
            hasTime: true,
            status: .daFare,
            source: SourceQuote(documentID: booking.id, documentName: booking.name, text: bookingSentence)
        )

        let booked = AgendaItem(
            kind: .attivita,
            title: "Prenotare la visita di controllo",
            date: date(2026, 11, 20),
            status: .fatto,
            source: SourceQuote(documentID: booking.id, documentName: booking.name, text: bookingSentence)
        )

        let screening = AgendaItem(
            kind: .attivita,
            title: "Prenotare lo screening del colon-retto",
            detail: "Prenotazione non ancora confermata",
            date: date(2026, 12, 15),
            status: .nonConfermato,
            source: SourceQuote(documentID: invite.id, documentName: invite.name, text: screeningSentence)
        )

        let giulia = TrustedPerson(name: "Giulia", relation: "figlia")

        let walk = Memory(text: "Il medico mi ha detto di camminare un po' ogni giorno per il ginocchio.", date: date(2026, 11, 28, 18, 10))

        return Seed(documents: [invite, booking, xray], items: [booked, visit, screening], people: [giulia],
                    memories: [walk])
    }
}
