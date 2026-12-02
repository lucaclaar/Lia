//
//  PreventionView.swift
//  Pulse
//
//  Gli screening gratuiti del Servizio Sanitario per fascia d'età (fonte: Ministero della Salute).
//  È informazione generale, la stessa per tutti: nessuna stima di rischio personale.
//  Il dato è incluso nell'app, quindi la schermata funziona anche senza internet.
//

import SwiftUI

struct ScreeningProgram: Identifiable {
    let id: String
    let name: String
    let who: String
    let ages: ClosedRange<Int>
    let women: Bool
    let men: Bool
    let frequency: String
    let icon: String
    let tint: Color
    /// Parola che compare nell'invito, per collegarlo all'agenda.
    let keyword: String

    static let all: [ScreeningProgram] = [
        ScreeningProgram(id: "mammo", name: "Screening mammografico", who: "Donne 50–69 anni", ages: 50...69,
                         women: true, men: false, frequency: "Ogni 2 anni", icon: "heart.text.square.fill",
                         tint: Theme.ochre, keyword: "mammograf"),
        ScreeningProgram(id: "colon", name: "Screening del colon-retto", who: "Donne e uomini 50–69 anni", ages: 50...69,
                         women: true, men: true, frequency: "Ogni 2 anni", icon: "shield.lefthalf.filled",
                         tint: Theme.navy, keyword: "colon"),
        ScreeningProgram(id: "cervice", name: "Screening della cervice uterina", who: "Donne 25–64 anni", ages: 25...64,
                         women: true, men: false, frequency: "Ogni 3 o 5 anni, secondo il test", icon: "staroflife.fill",
                         tint: Theme.greenText, keyword: "cervice"),
    ]
}

struct PreventionView: View {
    @Environment(AppStore.self) private var store
    @State private var showAddDocument = false

    var body: some View {
        let mine = ScreeningProgram.all.filter { $0.ages.contains(Demo.patientAge) && $0.women }
        let others = ScreeningProgram.all.filter { !mine.map(\.id).contains($0.id) }

        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Screening gratuiti per la tua età.")
                        .foregroundStyle(Theme.ink2)
                    Link(destination: URL(string: "https://www.salute.gov.it/new/it/tema/salute-della-donna/screening-oncologici/")!) {
                        HStack(spacing: 6) {
                            Image(systemName: "checkmark.seal.fill").foregroundStyle(Theme.greenText)
                            Text("Fonte: Ministero della Salute").foregroundStyle(Theme.navy)
                        }
                    }
                        .font(.caption.weight(.medium))
                        .padding(.horizontal, 12)
                        .padding(.vertical, 7)
                        .background(.white, in: .capsule)
                        .overlay(Capsule().strokeBorder(Theme.navy.opacity(0.1)))
                }

                ForEach(mine) { ProgramCard(program: $0) }

                Button { showAddDocument = true } label: {
                    HStack(spacing: 14) {
                        TintedIcon(systemImage: "doc.viewfinder", style: .green)
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Hai ricevuto una lettera?").font(.headline)
                            Text("Caricala per verificare le date e aggiungerle all’agenda.").font(.subheadline).foregroundStyle(.secondary)
                        }
                        Spacer(minLength: 0)
                        Image(systemName: "chevron.right").foregroundStyle(.tertiary)
                    }
                    .padding(16)
                    .background(.white, in: .rect(cornerRadius: Theme.cardRadius))
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)

                if !others.isEmpty {
                    Text("Altri programmi").font(.title3.bold()).padding(.top, 8)
                    ForEach(others) { ProgramCard(program: $0, compact: true) }
                }

                PreventionNewsSection()

                Text("Informazione generale, non personale: non è un consiglio sulla tua salute. Per dubbi chiedi al medico, al farmacista o ai servizi del SSN. Per le emergenze chiama il 112.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(16)
        }
        .background(Theme.ground)
        .navigationTitle("Prevenzione")
        .refreshable { await PreventionFeed.shared.refresh() }
        .sheet(isPresented: $showAddDocument) { AddDocumentSheet() }
    }
}

private struct ProgramCard: View {
    let program: ScreeningProgram
    var compact = false
    @Environment(AppStore.self) private var store

    var body: some View {
        let invite = store.items.first { $0.title.folded.contains(program.keyword) || ($0.source?.text.folded.contains(program.keyword) ?? false) }
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 14) {
                Image(systemName: program.icon)
                    .font(.system(size: 19, weight: .semibold))
                    .foregroundStyle(program.tint)
                    .frame(width: 40, height: 40)
                    .background(program.tint == Theme.ochre ? Theme.cream.opacity(0.2) : program.tint == Theme.navy ? Theme.navy.opacity(0.2) : Theme.green.opacity(0.2), in: .circle)
                VStack(alignment: .leading, spacing: 2) {
                    Text(program.name).font(.headline).foregroundStyle(Theme.navy)
                    Text("\(program.who) · \(program.frequency.lowercasedFirst)")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            if !compact, let invite {
                Divider()
                HStack {
                    Label {
                        Text(invite.status == .fatto ? "Prenotato" : "Invito ricevuto").foregroundStyle(Theme.navy)
                    } icon: {
                        Image(systemName: invite.status == .fatto ? "checkmark.circle.fill" : "envelope.open.fill")
                            .foregroundStyle(invite.status == .fatto ? Theme.greenText : Theme.ochre)
                    }
                        .font(.subheadline)
                    Spacer()
                    if invite.status != .fatto {
                        NavigationLink(value: TodayRoute.item(invite.id)) {
                            Label("Prenota", systemImage: "phone.fill")
                        }
                        .buttonStyle(ChipButtonStyle(filled: true))
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .background(.white, in: .rect(cornerRadius: Theme.cardRadius))
        .accessibilityElement(children: .contain)
    }
}

/// Notizie in tempo reale da enti pubblici. Si apre la pagina ufficiale, nell'app.
private struct PreventionNewsSection: View {
    private let feed = PreventionFeed.shared
    #if os(iOS)
    @State private var presentedURL: URL?
    #else
    @Environment(\.openURL) private var openURL
    #endif

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline) {
                Text("Novità sulla prevenzione").font(.title3.bold())
                Spacer()
                if feed.loading { ProgressView() }
            }
            .padding(.top, 8)

            if feed.news.isEmpty {
                if feed.failed {
                    Text("Fonti temporaneamente irraggiungibili.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
            } else {
                VStack(spacing: 0) {
                    ForEach(feed.news) { item in
                        Button {
                            if let url = URL(string: item.link) {
                                #if os(iOS)
                                presentedURL = url
                                #else
                                openURL(url)
                                #endif
                            }
                        } label: {
                            HStack(alignment: .top, spacing: 12) {
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(item.title)
                                        .font(.body)
                                        .foregroundStyle(.primary)
                                        .multilineTextAlignment(.leading)
                                        .fixedSize(horizontal: false, vertical: true)
                                    Text([item.source.components(separatedBy: " · ").first, item.date?.formatted(.dateTime.day().month(.wide).locale(Locale(identifier: "it_IT")))]
                                        .compactMap { $0 }.joined(separator: " · "))
                                        .font(.footnote)
                                        .foregroundStyle(.secondary)
                                }
                                Spacer(minLength: 0)
                                Image(systemName: "arrow.up.right").font(.footnote).foregroundStyle(.tertiary)
                            }
                            .padding(.vertical, 12)
                            .padding(.horizontal, 16)
                            .contentShape(.rect)
                        }
                        .buttonStyle(.plain)
                        .accessibilityHint("Apre la pagina ufficiale")
                        if item.id != feed.news.last?.id { Divider().padding(.leading, 16) }
                    }
                }
                .background(.white, in: .rect(cornerRadius: Theme.cardRadius))
            }

            Button {
                Task { await feed.refresh() }
            } label: {
                Label(feed.news.isEmpty ? "Cerca aggiornamenti" : "Aggiorna le notizie", systemImage: "arrow.clockwise")
                    .frame(minHeight: 44)
            }
            .disabled(feed.loading)

            Label {
                Text("Fonti: AGENAS e ECDC, feed pubblici" + (feed.updated.map { " · aggiornato \($0.formatted(.relative(presentation: .named).locale(Locale(identifier: "it_IT"))))" } ?? ""))
            } icon: {
                Image(systemName: "checkmark.seal.fill").foregroundStyle(Theme.greenText)
            }
            .font(.caption)
            .foregroundStyle(.secondary)
        }
        #if os(iOS)
        .sheet(item: $presentedURL) { url in
            SafariView(url: url).ignoresSafeArea()
        }
        #endif
    }
}
