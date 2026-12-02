//
//  ConfirmedActions.swift
//  Pulse224
//
//  Prima di segnare un'attività come fatta o inviare una richiesta al caregiver
//  l'app chiede SEMPRE conferma, con una domanda alla volta e risposte esplicite.
//

import SwiftUI

enum PendingAction: Identifiable, Hashable {
    case askHelp(itemID: UUID)
    case markDone(itemID: UUID)

    var id: Self { self }
}

struct ConfirmActionModifier: ViewModifier {
    @Binding var pending: PendingAction?
    @Binding var banner: String?
    @Environment(AppStore.self) private var store

    func body(content: Content) -> some View {
        content.alert(title, isPresented: isPresented, presenting: pending) { action in
            switch action {
            case .askHelp(let id):
                Button("Invia richiesta") { sendHelp(id) }
            case .markDone(let id):
                Button("Segna come fatto") { markDone(id) }
            }
            Button("Annulla", role: .cancel) {}
        } message: { action in
            switch action {
            case .askHelp:
                Text("Vedrà solo questa attività e potrà risponderti.")
            case .markDone:
                Text("Lo vedrai segnato anche nell'agenda.")
            }
        }
    }

    private var isPresented: Binding<Bool> {
        Binding(get: { pending != nil }, set: { if !$0 { pending = nil } })
    }

    private var title: String {
        switch pending {
        case .askHelp(let id):
            let name = store.caregiver.map { "\($0.name)" } ?? "la persona di fiducia"
            let what = store.item(id)?.title.lowercasedFirst ?? "questa attività"
            return "Vuoi inviare a \(name) la richiesta per \(what)?"
        case .markDone(let id):
            return "Vuoi segnare «\(store.item(id)?.title ?? "questa attività")» come fatto?"
        case nil:
            return ""
        }
    }

    private func sendHelp(_ id: UUID) {
        guard let person = store.caregiver, store.sendHelpRequest(for: id, to: person.id) != nil else {
            show("Non è stato possibile inviare la richiesta")
            return
        }
        show("Richiesta inviata a \(person.name)")
    }

    private func markDone(_ id: UUID) {
        store.setStatus(.fatto, for: id)
        show("Segnato come fatto")
    }

    private func show(_ text: String) {
        withAnimation { banner = text }
        Announce.say(text)
        Task {
            try? await Task.sleep(for: .seconds(6))
            withAnimation { if banner == text { banner = nil } }
        }
    }
}

extension View {
    func confirmingActions(_ pending: Binding<PendingAction?>, banner: Binding<String?>) -> some View {
        modifier(ConfirmActionModifier(pending: pending, banner: banner))
    }
}
