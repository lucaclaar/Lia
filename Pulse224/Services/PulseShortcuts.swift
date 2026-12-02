//
//  PulseShortcuts.swift
//  Pulse224
//
//  Comandi vocali per lo speaker di casa: usano lo stesso servizio dell'app.
//  Rispondono solo se lo speaker è collegato. Su uno speaker condiviso leggono
//  un avviso neutro e lasciano i dettagli nell'app. Prima di cambiare uno stato
//  chiedono conferma.
//

import AppIntents

@MainActor
enum SpeakerGate {
    static let notLinked = "Lo speaker non è collegato a Lia. Puoi collegarlo dalle impostazioni dell'app."

    /// Testo da leggere: completo, oppure neutro se lo speaker è condiviso.
    static func spoken(_ full: String, neutral: String) -> String {
        AppStore.shared.speakerShared ? neutral : full
    }
}

struct NextVisitIntent: AppIntent {
    static let title: LocalizedStringResource = "Prossima visita"
    static let description = IntentDescription("Legge la prossima visita dall’agenda di Lia.")
    static let supportedModes: IntentModes = .background

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        guard AppStore.shared.speakerLinked else { return .result(dialog: "\(SpeakerGate.notLinked)") }
        let reply = AssistantEngine.nextVisit(store: AppStore.shared.speakerAgenda)
        let text = SpeakerGate.spoken(reply.text, neutral: "Hai una visita in programma. Trovi i dettagli nell'app.")
        return .result(dialog: "\(text)")
    }
}

struct VisitPreparationIntent: AppIntent {
    static let title: LocalizedStringResource = "Preparazione della visita"
    static let description = IntentDescription("Legge le attività ancora da fare prima della prossima visita.")
    static let supportedModes: IntentModes = .background

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        guard AppStore.shared.speakerLinked else { return .result(dialog: "\(SpeakerGate.notLinked)") }
        let agenda = AppStore.shared.speakerAgenda
        let reply = AssistantEngine.tasksBeforeVisit(store: agenda)
        let open = agenda.nextVisit.map { agenda.openTasks(for: $0).count } ?? 0
        let neutral = open > 0 ? "Hai \(open) promemoria per la prossima visita. Trovi i dettagli nell'app."
                               : "Non hai promemoria per la prossima visita."
        return .result(dialog: "\(SpeakerGate.spoken(reply.text, neutral: neutral))")
    }
}

struct CompleteTaskIntent: AppIntent {
    static let title: LocalizedStringResource = "Segna un’attività come fatta"
    static let description = IntentDescription("Aggiorna l’agenda della demo dopo aver chiesto conferma.")
    static let supportedModes: IntentModes = .background

    @Parameter(title: "Attività", requestValueDialog: "Quale attività hai fatto?")
    var taskName: String

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        let store = AppStore.shared
        guard store.speakerLinked else { return .result(dialog: "\(SpeakerGate.notLinked)") }
        guard let item = AssistantEngine.bestMatch(taskName.folded, in: store.speakerAgenda.openTasks) else {
            return .result(dialog: "Non trovo questa attività fra quelle da fare nell’agenda della demo.")
        }

        try await requestConfirmation(dialog: "Vuoi segnare «\(item.title)» come fatto?")
        guard let current = store.item(item.id) else {
            return .result(dialog: "Questa attività non è più in agenda.")
        }
        if current.status == .fatto {
            return .result(dialog: "Questa attività è già segnata come fatta.")
        }
        store.setStatus(.fatto, for: item.id)
        return .result(dialog: "Ho aggiornato l’agenda. «\(item.title)» è fatto.")
    }
}

struct PulseShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: NextVisitIntent(),
            phrases: ["Quando è la prossima visita con \(.applicationName)"],
            shortTitle: "Prossima visita",
            systemImageName: "calendar"
        )
        AppShortcut(
            intent: VisitPreparationIntent(),
            phrases: ["Cosa devo fare prima della visita con \(.applicationName)"],
            shortTitle: "Preparazione della visita",
            systemImageName: "checklist"
        )
        AppShortcut(
            intent: CompleteTaskIntent(),
            phrases: ["Segna un'attività come fatta con \(.applicationName)"],
            shortTitle: "Segna come fatto",
            systemImageName: "checkmark.circle"
        )
    }
}
