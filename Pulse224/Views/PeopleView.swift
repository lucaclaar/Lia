//
//  PeopleView.swift
//  Pulse
//
//  Persone → Giulia: tre interruttori chiari e «Smetti di condividere». Niente altro.
//  Giulia riceve solo promemoria (data, ora, luogo, cosa fare): mai documenti, referti o chat.
//  L'app di Giulia qui è simulata, per la demo.
//

import SwiftUI

struct PeopleView: View {
    @Environment(AppStore.self) private var store
    @AppStorage("role.v1") private var roleRaw = ""
    @State private var confirmStop = false

    var body: some View {
        @Bindable var store = store
        NavigationStack {
            Form {
                if let person = store.caregiver {
                    Section {
                        VStack(spacing: 8) {
                            PersonAvatar(tint: Theme.navy, size: 80)
                            Text(person.name).font(.title2.bold())
                            Text("\(person.relation.capitalizedFirst) · caregiver").foregroundStyle(.secondary)
                            if let seen = store.lastSeen[.caregiver] {
                                Label("Ha aperto Lia \(seen.relativeIT)", systemImage: "eye.fill")
                                    .font(.footnote).foregroundStyle(Theme.greenText)
                            } else {
                                Label("Non ha ancora aperto Lia", systemImage: "eye.slash")
                                    .font(.footnote).foregroundStyle(.secondary)
                            }
                        }
                        .frame(maxWidth: .infinity)
                        .listRowBackground(Color.clear)
                        .accessibilityElement(children: .combine)
                    }

                    if person.hasAccess {
                        Section {
                            Toggle(isOn: $store.sharing.visits) {
                                Label("Le mie visite", systemImage: "calendar")
                            }
                            Toggle(isOn: $store.sharing.tasks) {
                                Label("Le cose da preparare", systemImage: "checklist")
                            }
                            Toggle(isOn: $store.sharing.alertIfNotBooked) {
                                Label("Un avviso se non prenoto", systemImage: "bell.fill")
                            }
                        } header: {
                            Text("\(person.name) riceve")
                        } footer: {
                            Label("Nel profilo di Giulia compaiono solo i promemoria che scegli. Documenti e conversazioni restano nel profilo di Anna.",
                                  systemImage: "lock.fill")
                        }
                        .frame(minHeight: 44)

                        Section {
                            Button("Smetti di condividere", role: .destructive) { confirmStop = true }
                                .frame(maxWidth: .infinity, minHeight: 44)
                        }
                    } else {
                        Section {
                            Text("Non condividi niente con \(person.name).").foregroundStyle(.secondary)
                            Button("Riprendi a condividere") {
                                store.setAccess(true, for: person.id)
                                Announce.say("Condivisione ripresa")
                            }
                            .frame(minHeight: 44)
                        }
                    }
                }

                let fromGiulia = store.activity.filter { $0.recipient == .paziente }
                if !fromGiulia.isEmpty {
                    Section("Da \(store.caregiver?.name ?? "Giulia")") {
                        ForEach(fromGiulia.prefix(5)) { e in
                            Label {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(e.text)
                                    Text(e.date.relativeIT).font(.caption).foregroundStyle(.secondary)
                                }
                            } icon: { Image(systemName: e.icon).foregroundStyle(Theme.greenText) }
                        }
                    }
                }

                Section {
                    Button {
                        withAnimation { roleRaw = AppRole.caregiver.rawValue }
                    } label: {
                        Label("Passa all'app di \(store.caregiver?.name ?? "Giulia")", systemImage: "arrow.left.arrow.right")
                            .frame(minHeight: 44)
                    }
                } header: {
                    Text("Demo")
                } footer: {
                    Text("I due profili della demo sono su questo dispositivo. Puoi cambiare profilo dal pulsante in alto.")
                }
            }
            .navigationTitle("Caregiver")
            .toolbar { ToolbarItem(placement: .liaLeading) { RoleSwitchButton() } }
            .alert("Vuoi smettere di condividere con \(store.caregiver?.name ?? "")?", isPresented: $confirmStop) {
                Button("Smetti di condividere", role: .destructive) {
                    if let p = store.caregiver { store.setAccess(false, for: p.id) }
                    Announce.say("Condivisione interrotta")
                }
                Button("Annulla", role: .cancel) {}
            } message: {
                Text("Non riceverà più i tuoi promemoria.")
            }
        }
    }
}

/// Stile di pulsante scelto a runtime.
struct AnyPrimitiveButtonStyle: PrimitiveButtonStyle {
    private let make: (Configuration) -> AnyView
    init<S: PrimitiveButtonStyle>(_ style: S) { make = { AnyView(style.makeBody(configuration: $0)) } }
    func makeBody(configuration: Configuration) -> some View { make(configuration) }
}
