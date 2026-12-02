//
//  CaregiverApp.swift
//  Lia
//
//  L'app di Giulia (caregiver). Vede SOLO logistica che Anna sceglie di condividere:
//  quando, dove, cosa fare, se l'ha fatto e se ha aperto l'app. Mai documenti, referti o chat.
//  Nella demo gira sullo stesso telefono: si torna ad Anna dal pulsante in alto a sinistra.
//

import SwiftUI

struct CaregiverRootView: View {
    @Environment(AppStore.self) private var store
    @AppStorage("caregiverOnboardingDone.v1") private var onboardingDone = false

    var body: some View {
        Group {
            if !onboardingDone {
                CaregiverInviteView {
                    withAnimation {
                        onboardingDone = true
                        store.caregiverAccepted = true
                        store.markSeen(.caregiver)
                    }
                }
            } else if store.caregiver?.hasAccess != true {
                NavigationStack {
                    ContentUnavailableView("\(Demo.patientName) ha smesso di condividere",
                                           systemImage: "hand.raised.fill",
                                           description: Text("Non ricevi più i suoi promemoria."))
                        .toolbar { ToolbarItem(placement: .liaLeading) { RoleSwitchButton() } }
                }
            } else {
                TabView {
                    Tab("Caregiver", systemImage: "heart.text.square.fill") {
                        NavigationStack { CaregiverHomeView() }
                    }
                    Tab("Attività", systemImage: "bell.fill") {
                        NavigationStack { CaregiverActivityView() }
                    }
                    .badge(store.activity.filter { $0.recipient == .caregiver }.count)
                    Tab("Impostazioni", systemImage: "gearshape.fill") {
                        NavigationStack { CaregiverSettingsView() }
                    }
                }
            }
        }
        .onAppear { if onboardingDone { store.caregiverAccepted = true } }
    }
}

// MARK: - Invito

/// Invito: cosa riceverà, cosa non vedrà mai, che può smettere quando vuole.
private struct CaregiverInviteView: View {
    let onAccept: () -> Void
    @AppStorage("role.v1") private var roleRaw = ""

    var body: some View {
        OnboardingPage(
            icon: nil,
            avatar: String(Demo.patientName.prefix(1)),
            title: "\(Demo.patientName) ti chiede di aiutarla",
            rows: [
                .init(icon: "calendar", tint: Theme.navy, title: "Le visite che sceglie lei",
                      text: "Data, ora e luogo, per accompagnarla o ricordarglielo."),
                .init(icon: "checklist", tint: Theme.green, title: "Le cose da preparare",
                      text: "Vedi cosa deve fare e se l'ha già fatto."),
                .init(icon: "bell.badge.fill", tint: Theme.navy, title: "Avvisi utili",
                      text: "Se ti chiede una mano o non ha ancora prenotato, ti arriva una notifica."),
                .init(icon: "lock.fill", tint: .gray, title: "Niente documenti né referti",
                      text: "Non vedrai mai i suoi documenti, i referti o le conversazioni."),
            ],
            note: "Tu o \(Demo.patientName) potete chiudere la condivisione in ogni momento.",
            primary: "Accetta e attiva le notifiche",
            secondary: "Non ora",
            onPrimary: {
                Task {
                    await LocalReminders.requestPermission()
                    onAccept()
                }
            },
            onSecondary: { withAnimation { roleRaw = "" } }
        )
    }
}

// MARK: - Home

struct CaregiverHomeView: View {
    @Environment(AppStore.self) private var store
    @State private var banner: String?

    var body: some View {
        let alerts = store.caregiverAlerts
        let visits = store.caregiverVisits
        let tasks = store.caregiverTasks
        let requests = store.requests.filter { $0.reply == nil }
        let done = tasks.filter { $0.status == .fatto }.count

        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                PatientHeader(done: done, total: tasks.count)

                if !alerts.isEmpty || !visits.isEmpty || !requests.isEmpty {
                    Text("Serve il tuo aiuto").font(.title3.bold()).foregroundStyle(Theme.navy)
                        .accessibilityAddTraits(.isHeader)
                }

                ForEach(alerts) { item in
                    TaskCard(icon: "exclamationmark.triangle.fill", tint: Theme.navy,
                             title: "\(Demo.patientName) non ha ancora prenotato",
                             detail: item.date.map { "Scade il \($0.itDayMonth)" } ?? "Scadenza da verificare") {
                        HStack(spacing: 10) {
                            Button("Ricordaglielo") {
                                store.log("\(store.caregiver?.name ?? "Giulia") ti ricorda: \(item.title.lowercasedFirst)",
                                          icon: "bell.fill", to: .paziente)
                                show("Promemoria inviato ad \(Demo.patientName)")
                            }
                            .buttonStyle(.bordered)
                            Button { show("Demo: chiamata simulata") } label: {
                                Label("Chiama", systemImage: "phone.fill")
                            }
                            .buttonStyle(.borderedProminent)
                        }
                        .controlSize(.regular)
                    }
                }

                ForEach(requests) { req in
                    TaskCard(icon: "hand.raised.fill", tint: Theme.navy,
                             title: "\(Demo.patientName) ti chiede una mano",
                             detail: req.message) {
                        HStack(spacing: 10) {
                            Button("Non riesco") { store.reply(to: req.id, text: "Non riesco"); show("Risposta inviata") }
                                .buttonStyle(.bordered)
                            Button("Ci penso io") { store.reply(to: req.id, text: "Ci penso io"); show("Risposta inviata") }
                                .buttonStyle(.borderedProminent)
                        }
                    }
                }

                ForEach(visits) { visit in
                    TaskCard(icon: "car.fill", tint: Theme.green,
                             title: "Accompagnare \(Demo.patientName)",
                             detail: [visit.whenText.capitalizedFirst, visit.detail].compactMap { $0 }.joined(separator: " · ")) {
                        if let r = store.caregiverResponses[visit.id] {
                            Label("Hai risposto: \(r)", systemImage: "checkmark.circle.fill")
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(Theme.greenText)
                        } else {
                            HStack(spacing: 10) {
                                Button("Non posso") { store.caregiverRespond(to: visit.id, "Non posso"); show("\(Demo.patientName) riceverà la risposta") }
                                    .buttonStyle(.bordered)
                                Button("Ci sono") { store.caregiverRespond(to: visit.id, "Ci sono"); show("\(Demo.patientName) riceverà la risposta") }
                                    .buttonStyle(.borderedProminent)
                            }
                        }
                    }
                }

                if !tasks.isEmpty {
                    Text("Promemoria di \(Demo.patientName)").font(.title3.bold()).foregroundStyle(Theme.navy).padding(.top, 4)
                    VStack(spacing: 0) {
                        ForEach(tasks) { t in
                            HStack(spacing: 12) {
                                Image(systemName: t.status == .fatto ? "checkmark.circle.fill" : "circle")
                                    .font(.title3)
                                    .foregroundStyle(t.status == .fatto ? Theme.green : Theme.navy)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(t.title).fixedSize(horizontal: false, vertical: true)
                                    Text(t.status == .fatto ? "Fatto" : t.whenText.capitalizedFirst)
                                        .font(.caption).foregroundStyle(.secondary)
                                }
                                Spacer(minLength: 0)
                            }
                            .padding(.vertical, 10)
                            .accessibilityElement(children: .combine)
                            if t.id != tasks.last?.id { Divider() }
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 4)
                    .background(Theme.surface, in: .rect(cornerRadius: Theme.cardRadius))
                }

                if alerts.isEmpty && visits.isEmpty && tasks.isEmpty && requests.isEmpty {
                    ContentUnavailableView("Niente da fare", systemImage: "checkmark.circle",
                                           description: Text("Qui trovi i promemoria che \(Demo.patientName) sceglie di condividere."))
                }

                Label("Non vedi documenti, referti o chat. \(Demo.patientName) sceglie cosa condividere.", systemImage: "lock.fill")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
            .padding(16)
        }
        .background(Theme.ground)
        .navigationTitle("Caregiver")
        .toolbar { ToolbarItem(placement: .liaLeading) { RoleSwitchButton() } }
        .confirmationBanner(banner)
    }

    private func show(_ text: String) {
        withAnimation { banner = text }
        Announce.say(text)
        Task {
            try? await Task.sleep(for: .seconds(3))
            withAnimation { if banner == text { banner = nil } }
        }
    }
}

/// Chi segui, se ha aperto l'app, a che punto è.
private struct PatientHeader: View {
    @Environment(AppStore.self) private var store
    let done: Int
    let total: Int

    var body: some View {
        HStack(spacing: 14) {
            PersonAvatar(tint: Theme.green, size: 56)
            VStack(alignment: .leading, spacing: 3) {
                Text(Demo.patientName).font(.title2.bold()).foregroundStyle(Theme.cream)
                if let seen = store.lastSeen[.paziente] {
                    Label("Ha aperto Lia \(seen.relativeIT)", systemImage: "eye.fill")
                        .font(.subheadline).foregroundStyle(Theme.cream.opacity(0.85))
                } else {
                    Label("Non ha ancora aperto Lia oggi", systemImage: "eye.slash")
                        .font(.subheadline).foregroundStyle(Theme.cream.opacity(0.85))
                }
                if total > 0 {
                    Text("\(done) su \(total) cose fatte")
                        .font(.subheadline.weight(.semibold)).foregroundStyle(Theme.greenText)
                }
            }
            Spacer(minLength: 0)
        }
        .padding(18)
        .background(Theme.navy, in: .rect(cornerRadius: Theme.cardRadius))
        .accessibilityElement(children: .combine)
    }
}

struct TaskCard<Actions: View>: View {
    let icon: String
    let tint: Color
    let title: String
    let detail: String
    @ViewBuilder var actions: Actions

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .top, spacing: 12) {
                Image(systemName: icon)
                    .foregroundStyle(tint)
                    .frame(width: 36, height: 36)
                    .background(tint.opacity(0.15), in: .circle)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(.headline).foregroundStyle(Theme.navy).fixedSize(horizontal: false, vertical: true)
                    if !detail.isEmpty {
                        Text(detail).font(.subheadline).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
            .accessibilityElement(children: .combine)
            actions
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .background(Theme.surface, in: .rect(cornerRadius: Theme.cardRadius))
    }
}

// MARK: - Attività (notifiche ricevute)

private struct CaregiverActivityView: View {
    @Environment(AppStore.self) private var store

    var body: some View {
        let events = store.activity.filter { $0.recipient == .caregiver }
        List {
            if events.isEmpty {
                ContentUnavailableView("Nessuna notifica", systemImage: "bell.slash",
                                       description: Text("Qui arrivano gli avvisi di \(Demo.patientName): richieste di aiuto, cose fatte, prenotazioni mancanti."))
            }
            ForEach(events) { e in
                HStack(alignment: .top, spacing: 12) {
                    Image(systemName: e.icon)
                        .foregroundStyle(Theme.greenText)
                        .frame(width: 28)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(e.text)
                        Text(e.date.relativeIT).font(.caption).foregroundStyle(.secondary)
                    }
                }
                .accessibilityElement(children: .combine)
            }
        }
        .navigationTitle("Attività")
        .toolbar { ToolbarItem(placement: .liaLeading) { RoleSwitchButton() } }
    }
}

// MARK: - Impostazioni di Giulia

private struct CaregiverSettingsView: View {
    @Environment(AppStore.self) private var store
    @AppStorage("caregiverOnboardingDone.v1") private var onboardingDone = false
    @State private var confirmLeave = false

    var body: some View {
        @Bindable var store = store
        Form {
            Section {
                HStack(spacing: 14) {
                    PersonAvatar(tint: Theme.navy, size: 48)
                    VStack(alignment: .leading) {
                        Text(store.caregiver?.name ?? "Giulia").font(.headline)
                        Text("Caregiver di \(Demo.patientName)").font(.subheadline).foregroundStyle(.secondary)
                    }
                }
            }
            Section {
                Toggle(isOn: $store.caregiverNotifications) {
                    Label("Mostra gli avvisi di Lia", systemImage: "bell.fill")
                }
            } header: {
                Text("Notifiche")
            } footer: {
                Text("Gli aggiornamenti sono sempre visibili nella scheda Attività.")
            }
            Section {
                Button("Smetti di aiutare \(Demo.patientName)", role: .destructive) { confirmLeave = true }
            }
        }
        .navigationTitle("Impostazioni")
        .toolbar { ToolbarItem(placement: .liaLeading) { RoleSwitchButton() } }
        .alert("Vuoi smettere di ricevere i promemoria di \(Demo.patientName)?", isPresented: $confirmLeave) {
            Button("Smetti", role: .destructive) {
                onboardingDone = false
                store.caregiverAccepted = false
            }
            Button("Annulla", role: .cancel) {}
        }
    }
}

extension Date {
    /// «oggi alle 14:20», «ieri alle 9:05», altrimenti la data.
    var relativeIT: String {
        let cal = Calendar.current
        let time = formatted(.dateTime.hour().minute().locale(Locale(identifier: "it_IT")))
        if cal.isDateInToday(self) { return "oggi alle \(time)" }
        if cal.isDateInYesterday(self) { return "ieri alle \(time)" }
        return itShort
    }
}
