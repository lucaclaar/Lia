//
//  AgendaView.swift
//  Pulse224
//
//  Visite e attività in ordine di data. Ogni riga dice «Da fare», «Fatto» o «Non confermato».
//

import SwiftUI

struct AgendaView: View {
    @Environment(AppStore.self) private var store

    var body: some View {
        let open = store.sortedItems.filter { $0.status != .fatto }
        let done = store.sortedItems.filter { $0.status == .fatto }
        List {
            if open.isEmpty {
                Section { Text("Niente in programma.").foregroundStyle(.secondary) }
            }
            // Giorno per giorno, in ordine: un giorno, una sezione.
            ForEach(DayGroup.make(open), id: \.title) { group in
                Section(group.title) {
                    ForEach(group.items) { item in
                        NavigationLink(value: TodayRoute.item(item.id)) { AgendaRow(item: item) }
                    }
                }
            }
            if !done.isEmpty {
                Section("Già fatto") {
                    ForEach(done) { item in
                        NavigationLink(value: TodayRoute.item(item.id)) { AgendaRow(item: item) }
                    }
                }
            }
        }
        .groupedScreen()
        .navigationTitle("Agenda")
    }
}

struct AgendaRow: View {
    let item: AgendaItem
    @Environment(AppStore.self) private var store

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            IconTile(systemImage: item.kind == .visita ? "stethoscope" : "checklist",
                     tint: item.status == .fatto ? .gray : Theme.primary)
            VStack(alignment: .leading, spacing: 4) {
                Text(item.title)
                    .font(.headline)
                    .foregroundStyle(item.status == .fatto ? .secondary : .primary)
                    .fixedSize(horizontal: false, vertical: true)
                Text(item.kind == .visita ? item.whenText.capitalizedFirst : "Entro \(item.whenText)")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                HStack(spacing: 8) {
                    StatusBadge(status: item.status)
                    if item.sharedWithCaregiver, let name = store.caregiver?.name {
                        Label("Con \(name)", systemImage: "person.2")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                }
                .padding(.top, 2)
            }
        }
        .padding(.vertical, 4)
        .accessibilityElement(children: .combine)
    }
}

struct ItemDetailView: View {
    let itemID: UUID
    @Environment(AppStore.self) private var store
    @State private var pending: PendingAction?
    @State private var banner: String?

    var body: some View {
        List {
            if let item = store.item(itemID) {
                Section {
                    VStack(alignment: .leading, spacing: 8) {
                        Text(item.title)
                            .font(.title2.bold())
                            .fixedSize(horizontal: false, vertical: true)
                            .accessibilityAddTraits(.isHeader)
                        StatusBadge(status: item.status)
                    }
                    .padding(.vertical, 4)
                    LabeledContent("Quando", value: item.whenText.capitalizedFirst)
                    if let detail = item.detail {
                        LabeledContent(item.kind == .visita ? "Dove" : "Note", value: detail)
                    }
                }

                if let source = item.source {
                    Section {
                        SourceQuoteView(quote: source)
                            .listRowInsets(EdgeInsets(top: 8, leading: 12, bottom: 8, trailing: 12))
                    } header: {
                        Text("Indicazione originale")
                    } footer: {
                        Text("È la frase esatta del documento da cui nasce questa attività.")
                    }
                }

                if let answer = store.caregiverResponses[item.id], let person = store.caregiver {
                    Section("\(person.name)") {
                        Label("\(person.name) ha risposto: «\(answer)»", systemImage: "person.fill.checkmark")
                    }
                }

                let reqs = store.requests(for: item.id)
                if !reqs.isEmpty, let person = store.caregiver {
                    Section("Richieste di aiuto") {
                        ForEach(reqs) { RequestRow(request: $0, personName: person.name) }
                    }
                }

                Section {
                    VStack(spacing: 10) {
                        NavigationLink(value: TodayRoute.assistant(focus: item.id)) {
                            BigButtonLabel(title: "Chiedi aiuto all'assistente", systemImage: "mic.fill")
                        }
                        .bigButtonStyle(.prominent)

                        if item.status != .fatto {
                            if let person = store.caregiver, person.hasAccess, store.isSynthetic(item),
                               !reqs.contains(where: { $0.reply == nil }) {
                                BigButton(title: "Chiedi aiuto a \(person.name)", systemImage: "person.fill.questionmark",
                                          style: .secondary) {
                                    pending = .askHelp(itemID: item.id)
                                }
                            }
                            BigButton(title: "Segna come fatto", systemImage: "checkmark.circle", style: .secondary) {
                                pending = .markDone(itemID: item.id)
                            }
                        } else {
                            BigButton(title: "Segna di nuovo come da fare", systemImage: "arrow.uturn.backward",
                                      style: .secondary) {
                                store.setStatus(.daFare, for: item.id)
                                Announce.say("Segnato come da fare")
                            }
                        }
                    }
                    .listRowBackground(Color.clear)
                    .listRowInsets(EdgeInsets())
                }
            } else {
                Text("Attività non trovata.")
            }
        }
        .groupedScreen()
        .navigationTitle("Dettaglio")
        .inlineTitle()
        .confirmationBanner(banner)
        .confirmingActions($pending, banner: $banner)
    }
}

struct RequestRow: View {
    let request: HelpRequest
    let personName: String

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(request.message)
                .font(.body)
                .fixedSize(horizontal: false, vertical: true)
            if let reply = request.reply {
                Label {
                    Text("\(personName): «\(reply)»").fixedSize(horizontal: false, vertical: true)
                } icon: {
                    Image(systemName: "bubble.left.fill").foregroundStyle(Theme.greenText)
                }
                .font(.subheadline.weight(.semibold))
            } else {
                Label("In attesa di risposta", systemImage: "hourglass")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 4)
        .accessibilityElement(children: .combine)
    }
}

/// Raggruppa le cose per giorno: «Oggi», «Domani», «Venerdì 4 dicembre», poi «Senza data».
struct DayGroup {
    let title: String
    let day: Date?
    let items: [AgendaItem]

    static func make(_ items: [AgendaItem]) -> [DayGroup] {
        let cal = Calendar.current
        let byDay = Dictionary(grouping: items) { $0.date.map { cal.startOfDay(for: $0) } }
        var groups = byDay.compactMap { day, list -> DayGroup? in
            guard let day else { return nil }
            let sorted = list.sorted { ($0.kind == .visita ? 1 : 0, $0.date ?? .distantFuture) < ($1.kind == .visita ? 1 : 0, $1.date ?? .distantFuture) }
            return DayGroup(title: title(for: day), day: day, items: sorted)
        }.sorted { $0.day! < $1.day! }
        if let undated = byDay[nil], !undated.isEmpty {
            groups.append(DayGroup(title: "Senza data", day: nil, items: undated))
        }
        return groups
    }

    static func title(for day: Date) -> String {
        let cal = Calendar.current
        if cal.isDateInToday(day) { return "Oggi" }
        if cal.isDateInTomorrow(day) { return "Domani" }
        if day < cal.startOfDay(for: .now) { return "Scaduto · " + day.itWeekdayDayMonth }
        return day.itWeekdayDayMonth.capitalizedFirst
    }
}
