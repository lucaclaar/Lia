//
//  AssistantView.swift
//  Pulse224
//
//  Conversazione in stile nativo: messaggi in ordine cronologico, barra in basso con
//  «Parla» e «Scrivi la domanda» sempre disponibili.
//  Stati chiari: «Ti ascolto» → «Ho capito questo» (correggibile) → risposta breve,
//  scritta e parlata, con «Riascolta» e «Mostra da dove viene».
//

import SwiftUI

struct Exchange: Identifiable {
    let id = UUID()
    var question: String
    var reply: AssistantReply
}

struct AssistantView: View {
    var focusItemID: UUID? = nil

    @Environment(AppStore.self) private var store
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOverOn

    @State private var voice = VoiceInput()
    @State private var speaker = SpeechOutput()
    @State private var exchanges: [Exchange] = []
    @State private var typed = ""
    @State private var pending: PendingAction?
    @State private var banner: String?
    @State private var showAddDocument = false
    @State private var didFocus = false
    @State private var callDoctor = false
    @State private var attachOpenedAt = Date.distantFuture
    @FocusState private var typing: Bool

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    if exchanges.isEmpty {
                        EmptyAssistant(onPick: ask)
                    }
                    ForEach(exchanges) { ex in
                        ExchangeView(exchange: ex, isLatest: ex.id == exchanges.last?.id,
                                     onReplay: speak, onAction: handle)
                            .id(ex.id)
                    }
                    SafetyNote()
                        .padding(.top, 4)
                        .id("bottom")
                }
                .padding()
            }
            .scrollDismissesKeyboard(.interactively)
            .onChange(of: exchanges.last?.id) { _, _ in
                withAnimation { proxy.scrollTo("bottom", anchor: .bottom) }
            }
        }
        .background(Theme.ground)
        .safeAreaInset(edge: .bottom, spacing: 0) {
            Composer(voice: voice, text: $typed, typing: $typing,
                     onStartVoice: speaker.stop,
                     onAdd: { attachOpenedAt = .now; showAddDocument = true },
                     onSend: { q in
                         ask(q)
                         typed = ""
                         typing = false
                     })
        }
        .navigationTitle("Assistente")
        .toolbar {
            ToolbarItem(placement: .principal) {
                VStack(spacing: 1) {
                    Text("Assistente").font(.headline).foregroundStyle(Theme.navy)
                    Label("Solo su questo iPhone", systemImage: "lock.fill")
                        .font(.caption2.weight(.medium))
                        .foregroundStyle(Theme.greenText)
                        .labelStyle(TightLabelStyle())
                }
            }
        }
        .inlineTitle()
        .confirmationBanner(banner)
        .confirmingActions($pending, banner: $banner)
        .sheet(isPresented: $showAddDocument, onDismiss: reportNewDocument) { AddDocumentSheet() }
        .confirmationDialog("Chiamare il tuo medico?", isPresented: $callDoctor, titleVisibility: .visible) {
            Button("Chiama \(Demo.doctorName)") {
                withAnimation { banner = "Demo: chiamata a \(Demo.doctorName) simulata" }
                Task {
                    try? await Task.sleep(for: .seconds(3))
                    withAnimation { banner = nil }
                }
            }
            Button("Annulla", role: .cancel) {}
        } message: {
            Text("Medico di famiglia")
        }
        .onAppear {
            #if DEBUG
            if UserDefaults.standard.bool(forKey: "demoAttach"), exchanges.isEmpty {
                attachOpenedAt = .now
                showAddDocument = true
            }
            if let demo = UserDefaults.standard.string(forKey: "demoChat"), exchanges.isEmpty {
                Task { for q in demo.split(separator: "|") { await askNow(String(q), focus: nil) } }
            }
            #endif
            if let focusItemID, !didFocus, let item = store.item(focusItemID) {
                didFocus = true
                ask("Aiutami con: \(item.title)", focus: focusItemID)
            }
        }
        .onDisappear {
            voice.cancel()
            speaker.stop()
        }
    }

    private func ask(_ question: String) { ask(question, focus: nil) }

    /// Dopo un allegato: Lia dice in chat cosa ha letto e cosa ha messo in agenda, giorno per giorno.
    private func reportNewDocument() {
        guard let last = store.lastImport, last.at > attachOpenedAt,
              let doc = store.document(last.id) else { return }
        let added = store.sortedItems.filter { $0.source?.documentID == doc.id }
        let notes = doc.sentences.filter { DocumentReader.isIndication($0.folded) }
        let therapy = doc.sentences.contains { DocumentReader.isTherapy($0.folded) }
        var parts: [String] = ["Ho letto il tuo documento: è un \(doc.kind.lowercasedFirst)."]
        if added.isEmpty {
            parts.append("Non ci sono appuntamenti o cose da fare con una data: l'ho salvato nell'Archivio.")
        } else {
            let list = added.map { item in
                item.title.lowercasedFirst + (item.date != nil ? " (\(item.whenText))" : "")
            }
            parts.append("Ho messo in agenda: " + list.joined(separator: "; ") + ".")
        }
        if !notes.isEmpty {
            parts.append("Il medico ha scritto anche \(notes.count == 1 ? "un'indicazione" : "\(notes.count) indicazioni") su alimentazione e stile di vita: le trovi nel documento, così come sono scritte.")
        }
        if therapy {
            parts.append("Le parti sui farmaci non le tocco: per quelle chiedi al medico o al farmacista.")
        }
        parts.append("Valori ed esiti non li interpreto: se hai dubbi, chiedi al medico.")
        let text = parts.joined(separator: " ")
        let citations = added.compactMap { item in
            item.source.map { Citation(quote: $0.text, who: doc.author ?? "Documento", date: doc.date,
                                       channel: .document(name: doc.name, id: doc.id)) }
        }
        let reply = AssistantReply(kind: .info, text: text,
                                   actions: added.isEmpty ? [] : [.openAgenda],
                                   citations: Array(citations.prefix(2)) + notes.prefix(2).map {
                                       Citation(quote: $0, who: "Indicazione del medico", date: doc.date,
                                                channel: .document(name: doc.name, id: doc.id))
                                   })
        withAnimation { exchanges.append(Exchange(question: "📎 \(doc.name)", reply: reply)) }
        if store.speakReplies && !voiceOverOn { speaker.speak(reply.spokenText) }
    }

    private func ask(_ question: String, focus: UUID?) {
        Task { await askNow(question, focus: focus) }
    }

    private func askNow(_ question: String, focus: UUID?) async {
        let q = question.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { return }
        // L'AI sul dispositivo capisce la domanda; la risposta la compone l'app con frasi esatte.
        let understood = focus == nil ? await OnDeviceAI.shared.understand(q) : nil
        let reply = AssistantEngine.reply(to: q, store: store, focus: focus, understood: understood)
        withAnimation { exchanges.append(Exchange(question: q, reply: reply)) }
        voice.cancel()
        if voiceOverOn {
            // Con VoiceOver attivo è VoiceOver a leggere la risposta, senza sovrapporsi.
            Announce.say(reply.spokenText)
        } else if store.speakReplies {
            speaker.speak(reply.spokenText)
        }
    }

    private func speak(_ text: String) {
        if voiceOverOn { Announce.say(text) } else { speaker.speak(text) }
    }

    private func handle(_ action: AssistantAction) {
        speaker.stop()
        switch action {
        case .askHelp(let id): pending = .askHelp(itemID: id)
        case .markDone(let id): pending = .markDone(itemID: id)
        case .addDocument:
            attachOpenedAt = .now
            showAddDocument = true
        case .openAgenda: break // gestito con NavigationLink
        case .callDoctor:
            callDoctor = true
        case .askDoctor(let q):
            store.addDoctorQuestion(q)
            withAnimation { banner = "Lo chiederai al medico" }
            Announce.say("Domanda segnata per il medico")
            Task {
                try? await Task.sleep(for: .seconds(4))
                withAnimation { if banner == "Lo chiederai al medico" { banner = nil } }
            }
        }
    }
}

// MARK: - Stato vuoto

private struct EmptyAssistant: View {
    let onPick: (String) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            OnDeviceChip()
            Text("Chiedimi dei tuoi documenti, delle visite o di cosa ti ha detto il medico.")
                .font(.title2.bold())
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
            Text("Ti rispondo solo con ciò che è scritto o che mi hai detto, e ti dico da dove viene.")
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.top, 8)
    }
}

// MARK: - Barra di input (come Messaggi)

private struct Composer: View {
    let voice: VoiceInput
    @Binding var text: String
    var typing: FocusState<Bool>.Binding
    let onStartVoice: () -> Void
    var onAdd: () -> Void = {}
    let onSend: (String) -> Void

    private var canSend: Bool { !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if case .failed(let message) = voice.phase {
                Label(message, systemImage: "exclamationmark.triangle.fill")
                    .font(.footnote)
                    .foregroundStyle(Theme.navy)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if voice.phase == .listening || voice.phase == .requestingPermission {
                HStack(spacing: 10) {
                    Image(systemName: "waveform")
                        .symbolEffect(.variableColor.iterative, isActive: true)
                        .foregroundStyle(Theme.greenText)
                        .accessibilityHidden(true)
                    Text(voice.transcript.isEmpty ? "Ti ascolto…" : voice.transcript)
                        .foregroundStyle(voice.transcript.isEmpty ? .secondary : .primary)
                        .lineLimit(3)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    Button { voice.cancel() } label: {
                        Image(systemName: "xmark.circle.fill").font(.title2).foregroundStyle(.secondary)
                    }
                    .accessibilityLabel("Annulla")
                    Button { voice.finish() } label: {
                        Image(systemName: "stop.circle.fill").font(.system(size: 32)).foregroundStyle(Theme.navy)
                    }
                    .accessibilityLabel("Ho finito di parlare")
                }
                .padding(.horizontal, 14)
                .frame(minHeight: 44)
                .background(Theme.surface, in: .capsule)
                .overlay(Capsule().strokeBorder(Theme.green, lineWidth: 1.5))
            } else {
                HStack(alignment: .bottom, spacing: 10) {
                    Button { onAdd() } label: {
                        Image(systemName: "plus")
                            .font(.title3.weight(.medium))
                            .foregroundStyle(Theme.navy)
                            .frame(width: 44, height: 44)
                    }
                    .buttonStyle(.glass)
                    .buttonBorderShape(.circle)
                    .accessibilityLabel("Carica un documento")

                    HStack(alignment: .center, spacing: 8) {
                        Image(systemName: "magnifyingglass").foregroundStyle(Theme.ink2)
                        TextField("Scrivi o chiedi a voce", text: $text, axis: .vertical)
                            .lineLimit(1...5)
                            .focused(typing)
                            .submitLabel(.send)
                            .onSubmit { if canSend { onSend(text) } }
                        if canSend {
                            Button { onSend(text) } label: {
                                Image(systemName: "arrow.up.circle.fill")
                                    .font(.system(size: 26))
                                    .foregroundStyle(Theme.greenText)
                            }
                            .accessibilityLabel("Invia")
                        } else {
                            Button {
                                typing.wrappedValue = false
                                onStartVoice()
                                Task { await voice.start() }
                            } label: {
                                Image(systemName: "mic.fill").foregroundStyle(Theme.ink2)
                            }
                            .accessibilityLabel("Parla")
                        }
                    }
                    .padding(.horizontal, 14)
                    .frame(minHeight: 44)
                    .glassEffect(.regular, in: .capsule)
                }
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
        .onChange(of: voice.phase) { _, phase in
            // Quello che ho capito va nel campo: si corregge e si invia, come in Messaggi.
            if phase == .understood {
                text = voice.transcript
                typing.wrappedValue = true
            }
        }
    }
}

// MARK: - Messaggi

private struct ExchangeView: View {
    let exchange: Exchange
    let isLatest: Bool
    let onReplay: (String) -> Void
    let onAction: (AssistantAction) -> Void

    @Environment(AppStore.self) private var store
    @State private var showSources = false

    @ViewBuilder private var replyChips: some View {
        let reply = exchange.reply
        Button { onReplay(reply.spokenText) } label: {
            Label("Riascolta", systemImage: "speaker.wave.2.fill")
        }
        if !reply.sources.isEmpty {
            Button { withAnimation { showSources.toggle() } } label: {
                Label(showSources ? "Nascondi fonte" : "Fonte",
                      systemImage: "doc.text.magnifyingglass")
            }
        }
    }

    var body: some View {
        let reply = exchange.reply
        VStack(alignment: .leading, spacing: 10) {
            // Domanda: a destra, colore primario.
            HStack {
                Spacer(minLength: 48)
                Text(exchange.question)
                    .font(.body)
                    .foregroundStyle(Theme.navy)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 10)
                    .background(Theme.green, in: .rect(cornerRadius: 20))
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityLabel("Hai chiesto: \(exchange.question)")
            }

            // Risposta: a sinistra, superficie.
            VStack(alignment: .leading, spacing: 12) {
                if reply.kind == .emergency || reply.kind == .safety {
                    Label(reply.kind == .emergency ? "Emergenza" : "Chiedi a un professionista",
                          systemImage: reply.kind == .emergency ? "phone.fill" : "cross.case.fill")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(reply.kind == .emergency ? .red : Theme.primary)
                }
                if let intro = reply.intro {
                    Text(intro).font(.body.weight(.semibold)).fixedSize(horizontal: false, vertical: true)
                }
                Text(reply.text)
                    .font(.body)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityLabel("Risposta: \(reply.text)")
                if reply.kind == .crisis {
                    CrisisSupportCard()
                }

                ForEach(reply.citations, id: \.self) { CitationView(citation: $0) }

                if isLatest {
                    // Su una riga; con il testo molto grande, una sotto l'altra.
                    ViewThatFits(in: .horizontal) {
                        HStack(spacing: 8) { replyChips }
                        VStack(alignment: .leading, spacing: 0) { replyChips }
                    }
                    .buttonStyle(ChipButtonStyle())

                    if showSources {
                        ForEach(reply.sources, id: \.self) { SourceQuoteView(quote: $0) }
                    }
                }
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .foregroundStyle(Theme.navy)
            .background(.white, in: .rect(cornerRadius: 20))
            .padding(.trailing, 24)

            if isLatest && !reply.actions.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    ForEach(Array(reply.actions.enumerated()), id: \.element) { index, action in
                        actionButton(action, prominent: index == 0)
                    }
                }
                .padding(.top, 2)
            }
        }
    }

    /// Azioni suggerite: capsule piccole allineate a sinistra, come le risposte rapide di sistema.
    @ViewBuilder private func actionButton(_ action: AssistantAction, prominent: Bool) -> some View {
        Group {
            switch action {
            case .askHelp(let id):
                if let person = store.caregiver, store.item(id) != nil {
                    chip("Chiedi aiuto a \(person.name)", "person.fill.questionmark", prominent) { onAction(action) }
                }
            case .markDone(let id):
                if let item = store.item(id), item.status != .fatto {
                    chip("Segna come fatto", "checkmark.circle", prominent) { onAction(action) }
                }
            case .openAgenda:
                NavigationLink(value: TodayRoute.agenda) {
                    Label("Apri l'agenda", systemImage: "calendar")
                }
                .buttonStyle(ChipButtonStyle())
            case .addDocument:
                chip("Carica un documento", "doc.badge.plus", prominent) { onAction(action) }
            case .callDoctor:
                chip("Chiama il medico", "phone.fill", prominent) { onAction(action) }
            case .askDoctor:
                chip("Chiedilo alla visita", "questionmark.bubble", false) { onAction(action) }
            }
        }
        .buttonBorderShape(.capsule)
        .controlSize(.regular)
        .tint(Theme.navy)
    }

    @ViewBuilder private func chip(_ title: String, _ icon: String, _ prominent: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) { Label(title, systemImage: icon) }
            .buttonStyle(ChipButtonStyle(filled: prominent))
    }
}

/// Capsula secondaria del design (#EFEBE4, testo blu); `filled` = verde pieno.
struct ChipButtonStyle: ButtonStyle {
    var filled = false
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.subheadline.weight(.medium))
            .lineLimit(1)
            .fixedSize(horizontal: true, vertical: false)
            .foregroundStyle(filled ? Color.white : Theme.navy)
            .padding(.horizontal, 14)
            .frame(minHeight: 34)
            .background(filled ? Theme.navy : Theme.chip, in: .capsule)
            .opacity(configuration.isPressed ? 0.7 : 1)
            .frame(minHeight: 44)
            .contentShape(.rect)
    }
}

struct TightLabelStyle: LabelStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 3) { configuration.icon; configuration.title }
    }
}
