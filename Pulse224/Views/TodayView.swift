//
//  TodayView.swift
//  Pulse
//
//  Home «Oggi», come nel design di Sketch: l'orb dell'assistente in alto (toccalo e parli),
//  il prossimo appuntamento, le cose da preparare, Carica e Prevenzione.
//

import SwiftUI

enum TodayRoute: Hashable {
    case assistant(focus: UUID?)
    case agenda
    case item(UUID)
    case settings
    case speaker
    case prevention
}

extension View {
    /// Le destinazioni comuni a tutte le schede.
    func pulseRoutes() -> some View {
        navigationDestination(for: TodayRoute.self) { route in
            switch route {
            case .assistant(let focus): AssistantView(focusItemID: focus)
            case .agenda: AgendaView()
            case .item(let id): ItemDetailView(itemID: id)
            case .settings: SettingsView()
            case .speaker: SpeakerSettingsView()
            case .prevention: PreventionView()
            }
        }
    }
}

struct TodayView: View {
    @Environment(AppStore.self) private var store
    @State private var path: [TodayRoute] = []
    @State private var showVoice = false
    @State private var showAddDocument = false

    var body: some View {
        NavigationStack(path: $path) {
            ScrollView {
                VStack(spacing: 24) {
                    greeting
                    if let visit = store.nextVisit { NextVisitCard(visit: visit) }
                    PrepareSection(onAdd: { showAddDocument = true })
                    if !store.doctorQuestions.isEmpty { DoctorQuestionsCard() }
                    shortcuts
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 24)
            }
            .background(Theme.ground)
            .toolbar {
                ToolbarItem(placement: .liaLeading) { RoleSwitchButton() }
                ToolbarItem(placement: .liaTrailing) {
                    NavigationLink(value: TodayRoute.settings) {
                        Image(systemName: "gearshape")
                    }
                    .accessibilityLabel("Impostazioni")
                }
            }
            .pulseRoutes()
            #if os(macOS)
            .sheet(isPresented: $showVoice) { VoiceAssistantView().frame(minWidth: 420, minHeight: 640) }
            #else
            .fullScreenCover(isPresented: $showVoice) { VoiceAssistantView() }
            #endif
            .onAppear {
                #if DEBUG
                if UserDefaults.standard.bool(forKey: "demoVoice") { showVoice = true }
                if UserDefaults.standard.bool(forKey: "demoPrevention") { path = [.prevention] }
                if UserDefaults.standard.bool(forKey: "demoSettings") { path = [.settings] }
                if UserDefaults.standard.bool(forKey: "demoSpeaker") { path = [.settings, .speaker] }
                if UserDefaults.standard.bool(forKey: "demoAdd") { showAddDocument = true }
                #endif
            }
            .sheet(isPresented: $showAddDocument) { AddDocumentSheet() }
        }
    }

    /// L'assistente vocale: tocca la sfera e parli.
    private var greeting: some View {
        VStack(spacing: 14) {
            Button { showVoice = true } label: {
                AssistantOrb(size: 120)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Parla con Lia")
            .accessibilityHint("Apre l'assistente vocale")
            .padding(.top, 8)

            VStack(spacing: 4) {
                Text("Ciao \(Demo.patientName)")
                    .font(.title.weight(.semibold))
                    .foregroundStyle(Theme.navy)
                    .accessibilityAddTraits(.isHeader)
                Text("Tocca per parlare")
                    .font(.body)
                    .foregroundStyle(Theme.ink2)
            }
            OnDeviceChip(text: "Elaborato solo su questo iPhone")
        }
        .frame(maxWidth: .infinity)
    }

    private var shortcuts: some View {
        LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)], spacing: 12) {
            Button { showAddDocument = true } label: {
                ShortcutTile(icon: "doc.badge.plus", title: "Carica", subtitle: "PDF o foto")
            }
            .accessibilityIdentifier("today.import")
            NavigationLink(value: TodayRoute.prevention) {
                ShortcutTile(icon: "checkmark.seal.fill", title: "Prevenzione", subtitle: "Screening")
            }
        }
        .buttonStyle(.plain)
    }
}

/// Il prossimo appuntamento, con quante cose mancano.
private struct NextVisitCard: View {
    let visit: AgendaItem
    @Environment(AppStore.self) private var store

    var body: some View {
        let open = store.openTasks(for: visit).count
        NavigationLink(value: TodayRoute.item(visit.id)) {
            HStack(spacing: 14) {
                TintedIcon(systemImage: "bell.fill", style: .ochre)
                VStack(alignment: .leading, spacing: 2) {
                    Text(visit.title).font(.headline).foregroundStyle(Theme.navy)
                    Text(visit.shortWhen + (open > 0 ? (open == 1 ? " · Manca 1 cosa" : " · Mancano \(open) cose") : ""))
                        .font(.subheadline)
                        .foregroundStyle(Theme.ink2)
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(.tertiary)
            }
            .padding(16)
            .background(.white, in: .rect(cornerRadius: Theme.cardRadius))
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityHint("Apre il dettaglio della visita")
    }
}

/// «Da preparare»: le attività legate alle visite, da fare e già fatte.
private struct PrepareSection: View {
    @Environment(AppStore.self) private var store
    var onAdd: () -> Void = {}

    var body: some View {
        let items = store.sortedItems.filter { $0.kind == .attivita }
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Da preparare").font(.title3.weight(.semibold)).foregroundStyle(Theme.navy).accessibilityAddTraits(.isHeader)
                Spacer()
                NavigationLink("Agenda", value: TodayRoute.agenda)
                    .foregroundStyle(Theme.greenText)
            }
            if items.isEmpty {
                Button(action: onAdd) {
                    HStack(spacing: 12) {
                        TintedIcon(systemImage: "doc.viewfinder", style: .green)
                        Text("Fotografa il promemoria della visita: trovo io cosa preparare.")
                            .foregroundStyle(.secondary)
                            .multilineTextAlignment(.leading)
                        Spacer(minLength: 0)
                    }
                    .padding(16)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(.white, in: .rect(cornerRadius: Theme.cardRadius))
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
            } else {
                // Solo i prossimi giorni, in ordine di data: al massimo 2 tessere, il resto è nell'Agenda.
                let upcoming = DayGroup.make(items.filter { $0.status != .fatto && $0.date != nil })
                    .flatMap(\.items).prefix(2)
                let recentDone = items.filter { $0.status == .fatto }.suffix(max(0, 2 - upcoming.count))
                LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)], spacing: 12) {
                    ForEach(Array(upcoming) + Array(recentDone)) { item in
                        NavigationLink(value: TodayRoute.item(item.id)) { PrepareTile(item: item) }
                            .buttonStyle(.plain)
                    }
                }
            }
        }
    }
}

private struct PrepareTile: View {
    let item: AgendaItem

    var body: some View {
        let done = item.status == .fatto
        VStack(alignment: .leading, spacing: 0) {
            TintedIcon(systemImage: done ? "checkmark.circle.fill" : icon, style: done ? .green : .ochre)
                .padding(.bottom, 14)
            Text(item.title)
                .font(.headline)
                .foregroundStyle(Theme.navy)
                .lineLimit(3)
                .minimumScaleFactor(0.9)
                .fixedSize(horizontal: false, vertical: true)
            if let subtitle {
                Text(subtitle)
                    .font(.subheadline)
                    .foregroundStyle(Theme.ink2)
                    .lineLimit(1)
                    .padding(.top, 2)
            }
            Spacer(minLength: 12)
            Text(done ? "FATTO" : (item.date.map { "ENTRO \($0.itWeekdayShort.uppercased())" } ?? "DA FARE"))
                .font(.caption.weight(.semibold))
                .kerning(0.4)
                .foregroundStyle(done ? Theme.greenText : Theme.ochre)
        }
        .frame(maxWidth: .infinity, minHeight: 124, alignment: .topLeading)
        .padding(16)
        .background(.white, in: .rect(cornerRadius: Theme.cardRadius))
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(item.title). \(done ? "Fatto" : "Da fare")")
    }

    private var icon: String {
        let t = item.title.folded
        if t.contains("prelievo") || t.contains("digiuno") { return "drop.fill" }
        if t.contains("referto") || t.contains("impegnativa") || t.contains("document") { return "doc.text.fill" }
        if t.contains("prenot") || t.contains("screening") { return "phone.fill" }
        if t.contains("arriv") || t.contains("tessera") { return "clock.fill" }
        return "checklist"
    }

    private var subtitle: String? {
        guard let d = item.date else { return nil }
        let cal = Calendar.current
        if cal.isDateInToday(d) { return item.hasTime ? "Oggi alle \(d.itTime)" : "Oggi" }
        if cal.isDateInTomorrow(d) { return item.hasTime ? "Domani alle \(d.itTime)" : "Domani" }
        return item.visitID != nil ? "Prima della visita" : d.itWeekdayDayMonth.capitalizedFirst
    }
}

/// Le domande segnate per il medico (l'assistente non risponde nel merito).
private struct DoctorQuestionsCard: View {
    @Environment(AppStore.self) private var store

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Da chiedere al medico").font(.title3.bold()).accessibilityAddTraits(.isHeader)
            PulseCard {
                ForEach(store.doctorQuestions) { q in
                    HStack(alignment: .top, spacing: 10) {
                        Image(systemName: "questionmark.bubble.fill").foregroundStyle(Theme.navy)
                        Text(q.text).fixedSize(horizontal: false, vertical: true)
                        Spacer(minLength: 0)
                        Button {
                            withAnimation { store.removeDoctorQuestion(q.id) }
                        } label: {
                            Image(systemName: "checkmark.circle").font(.title3)
                        }
                        .accessibilityLabel("Chiesto, togli dall'elenco")
                    }
                }
            }
        }
    }
}

private struct ShortcutTile: View {
    let icon: String
    let title: String
    let subtitle: String

    var body: some View {
        HStack(spacing: 10) {
            TintedIcon(systemImage: icon, style: .green)
            VStack(alignment: .leading, spacing: 1) {
                Text(title).font(.headline).foregroundStyle(Theme.navy)
                    .lineLimit(1).minimumScaleFactor(0.75)
                Text(subtitle).font(.subheadline).foregroundStyle(Theme.ink2)
                    .lineLimit(1).minimumScaleFactor(0.8)
            }
            Spacer(minLength: 0)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.white, in: .rect(cornerRadius: Theme.cardRadius))
        .contentShape(.rect)
        .accessibilityElement(children: .combine)
    }
}

extension String {
    var capitalizedFirst: String {
        guard let f = first else { return self }
        return f.uppercased() + dropFirst()
    }
}

extension AgendaItem {
    /// «Ven 4 dic, 10:30»
    var shortWhen: String {
        guard let d = date else { return "Senza data" }
        let day = d.formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated).locale(Locale(identifier: "it_IT"))).capitalizedFirst
        return hasTime ? "\(day), \(d.itTime)" : day
    }
}

extension Date {
    /// «ven 4 dic»
    var itWeekdayShort: String {
        formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated).locale(Locale(identifier: "it_IT")))
    }
}
