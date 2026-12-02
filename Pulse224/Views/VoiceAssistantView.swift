//
//  VoiceAssistantView.swift
//  Lia
//
//  Si apre toccando l'orb nella Home. Conversazione a voce che «ricorda» i documenti
//  e le cose dette, e per ogni informazione dice chi, quando e come.
//  Non si sostituisce mai al medico: niente consigli, solo ciò che è scritto o detto.
//  Tutto sul dispositivo (riconoscimento vocale on-device, nessun server).
//

import SwiftUI

struct VoiceAssistantView: View {
    @Environment(AppStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOverOn

    @State private var voice = VoiceInput()
    @State private var speaker = SpeechOutput()
    @State private var turns: [Exchange] = []
    @State private var typing = false
    @State private var typed = ""
    @State private var savedQuestion: String?
    @State private var thinking = false
    private let ai = OnDeviceAI.shared
    @FocusState private var fieldFocused: Bool

    private var listening: Bool { voice.phase == .listening || voice.phase == .requestingPermission }

    var body: some View {
        ZStack(alignment: .bottom) {
            Theme.ground.ignoresSafeArea()
                .overlay(alignment: .bottom) { glow }
                .clipped()
                .ignoresSafeArea()

            ScrollViewReader { proxy in
                ScrollView {
                    VStack(alignment: .leading, spacing: 28) {
                        if turns.isEmpty && !listening {
                            Text("Chiedimi cosa ti ha detto il medico, cosa c'è nei tuoi documenti o quando è la prossima visita.")
                                .font(.title2)
                                .foregroundStyle(Theme.ink2)
                                .fixedSize(horizontal: false, vertical: true)
                                .padding(.top, 8)
                        }
                        ForEach(turns) { turn in
                            VoiceTurnView(turn: turn, onAskDoctor: askDoctor)
                                .id(turn.id)
                        }
                        if listening, !voice.transcript.isEmpty {
                            Text("«\(voice.transcript)»")
                                .font(.title2.weight(.semibold))
                                .foregroundStyle(Theme.ink2)
                        }
                        Color.clear.frame(height: 1).id("end")
                    }
                    .padding(.horizontal, 24)
                    .padding(.top, 72)
                    .padding(.bottom, 200)
                }
                .scrollDismissesKeyboard(.interactively)
                .onChange(of: turns.count) { _, _ in withAnimation { proxy.scrollTo("end", anchor: .bottom) } }
            }

            controls
        }
        .overlay(alignment: .topLeading) {
            Button { close() } label: {
                Image(systemName: "xmark")
                    .font(.headline)
                    .foregroundStyle(Theme.navy)
                    .frame(width: 44, height: 44)
            }
            .buttonStyle(.glass)
            .buttonBorderShape(.circle)
            .padding(.leading, 16)
            .padding(.top, 8)
            .accessibilityLabel("Chiudi")
        }
        .overlay(alignment: .top) {
            if let savedQuestion {
                ConfirmationBanner(text: "Lo chiederai al medico: «\(savedQuestion)»")
                    .padding(.top, 60)
            }
        }
        .animation(.snappy, value: savedQuestion)
        .preferredColorScheme(.light)
        .foregroundStyle(Theme.navy)
        .task {
            ai.prewarm()
            #if DEBUG
            // Solo per provare: -demoAsk "domanda" (più domande separate da |)
            if let demo = UserDefaults.standard.string(forKey: "demoAsk") {
                for q in demo.split(separator: "|") { await askNow(String(q)) }
                return
            }
            #endif
            // Si apre già in ascolto, come un assistente di sistema.
            if !voiceOverOn { await voice.start() }
        }
        .onChange(of: voice.phase) { _, phase in
            if phase == .understood { ask(voice.transcript) }
        }
        .onDisappear {
            voice.cancel()
            speaker.stop()
        }
    }

    // MARK: - Colori Lia
    static let navy = Color(red: 0x2A / 255, green: 0x2A / 255, blue: 0x72 / 255)
    static let navyDeep = Color(red: 0x1E / 255, green: 0x1E / 255, blue: 0x5A / 255)
    static let green = Color(red: 0x56 / 255, green: 0xC1 / 255, blue: 0xA3 / 255)
    static let cream = Color(red: 0xFA / 255, green: 0xEA / 255, blue: 0xD2 / 255)

    // MARK: - Parti

    private var glow: some View {
        Ellipse()
            .fill(AngularGradient(colors: [Theme.green, Theme.cream, Theme.lavender, Theme.green], center: .center))
            .frame(width: 520, height: 260)
            .blur(radius: 70)
            .opacity(listening ? 0.55 : 0.3)
            .offset(y: 160)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
            .animation(.easeInOut(duration: 0.5), value: listening)
    }

    private var controls: some View {
        VStack(spacing: 14) {
            Text(statusText)
                .font(.subheadline.weight(.medium))
                .foregroundStyle(Theme.navy.opacity(0.7))
                .multilineTextAlignment(.center)
                .accessibilityAddTraits(.updatesFrequently)

            if typing {
                HStack(spacing: 8) {
                    TextField("Scrivi la domanda", text: $typed, axis: .vertical)
                        .lineLimit(1...3)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 12)
                        .background(.white, in: .capsule)
                        .focused($fieldFocused)
                        .submitLabel(.send)
                        .onSubmit(sendTyped)
                    Button(action: sendTyped) {
                        Image(systemName: "arrow.up.circle.fill").font(.system(size: 40))
                    }
                    .disabled(typed.trimmingCharacters(in: .whitespaces).isEmpty)
                    .accessibilityLabel("Invia")
                }
                .padding(.horizontal, 20)
            }

            HStack {
                Button {
                    voice.cancel()
                    typing.toggle()
                    fieldFocused = typing
                } label: {
                    Image(systemName: typing ? "mic.fill" : "keyboard")
                        .font(.title3)
                        .foregroundStyle(Theme.navy)
                        .frame(width: 52, height: 52)
                }
                .buttonStyle(.glass)
                .buttonBorderShape(.circle)
                .accessibilityLabel(typing ? "Parla invece di scrivere" : "Scrivi invece di parlare")

                Spacer()

                Button(action: toggleListening) {
                    AssistantOrb(size: 84, listening: listening)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(listening ? "Ho finito di parlare" : "Parla con l'assistente")
                .accessibilityHint(listening ? "Tocca quando hai finito la domanda" : "Inizia ad ascoltare")

                Spacer()

                Color.clear.frame(width: 52, height: 52)
            }
            .padding(.horizontal, 32)
        }
        .padding(.bottom, 12)
    }

    private var statusText: String {
        switch voice.phase {
        case .requestingPermission: "Attivo il microfono…"
        case .listening: "Ti ascolto… tocca quando hai finito"
        case _ where thinking: "Sto cercando nei tuoi documenti…"
        case .failed(let message): message
        default: typing ? "Scrivi la tua domanda" : "Tocca per parlare"
        }
    }

    // MARK: - Azioni

    private func toggleListening() {
        speaker.stop()
        if voice.phase == .listening {
            voice.finish()
        } else {
            typing = false
            Task { await voice.start() }
        }
    }

    private func sendTyped() {
        let q = typed
        typed = ""
        fieldFocused = false
        ask(q)
    }

    private func ask(_ question: String) {
        Task { await askNow(question) }
    }

    private func askNow(_ question: String) async {
        let q = question.trimmingCharacters(in: .whitespacesAndNewlines)
        voice.cancel()
        guard !q.isEmpty else { return }
        thinking = true
        // L'AI sul dispositivo capisce la domanda; la risposta la compone l'app con frasi esatte.
        let understood = await ai.understand(q)
        let reply = AssistantEngine.reply(to: q, store: store, understood: understood)
        thinking = false
        withAnimation { turns.append(Exchange(question: q, reply: reply)) }
        if reply.kind == .crisis {
            // Niente microfono aperto: la persona vede subito chi chiamare.
            voice.cancel()
            typing = false
        }
        if voiceOverOn {
            Announce.say(reply.spokenText)
        } else if store.speakReplies {
            speaker.speak(reply.spokenText)
        }
    }

    private func askDoctor(_ question: String) {
        store.addDoctorQuestion(question)
        Announce.say("Domanda segnata per il medico")
        withAnimation { savedQuestion = question }
        Task {
            try? await Task.sleep(for: .seconds(4))
            withAnimation { if savedQuestion == question { savedQuestion = nil } }
        }
    }

    private func close() {
        voice.cancel()
        speaker.stop()
        dismiss()
    }
}

/// Una domanda e la risposta, con le frasi citate e la loro fonte.
private struct VoiceTurnView: View {
    let turn: Exchange
    let onAskDoctor: (String) -> Void
    @Environment(AppStore.self) private var store

    var body: some View {
        let reply = turn.reply
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text("«\(turn.question)»")
                    .font(.title2.weight(.semibold))
                    .foregroundStyle(Theme.ink2)
                    .fixedSize(horizontal: false, vertical: true)
                if reply.understoodByAI {
                    Image(systemName: "sparkles")
                        .foregroundStyle(Theme.navy)
                        .accessibilityLabel("Capita dall'intelligenza artificiale sul dispositivo")
                }
            }
            .accessibilityElement(children: .combine)
            .accessibilityLabel("Hai chiesto: \(turn.question)")

            if reply.kind == .crisis {
                Text(reply.text)
                    .font(.title3)
                    .fixedSize(horizontal: false, vertical: true)
                CrisisSupportCard()
            } else if reply.kind == .emergency {
                Label("Chiama il 112", systemImage: "phone.fill")
                    .font(.title3.weight(.bold))
                    .foregroundStyle(.red)
            }

            if reply.kind == .crisis {
                EmptyView()
            } else if reply.kind == .recall {
                if let intro = reply.intro {
                    Text(intro).font(.title2.weight(.semibold)).foregroundStyle(Theme.navy)
                }
                // Il «chi/quando» si dice una volta sola per ogni gruppo di frasi della stessa fonte.
                ForEach(Array(reply.citations.enumerated()), id: \.offset) { i, c in
                    VStack(alignment: .leading, spacing: 8) {
                        if i == 0 || reply.citations[i - 1].lead != c.lead {
                            Text(c.lead).font(.title3)
                        }
                        CitationView(citation: c)
                    }
                }
                Text(reply.text)
                    .font(.subheadline)
                    .foregroundStyle(Theme.ink2)
                    .fixedSize(horizontal: false, vertical: true)
            } else {
                Text(reply.text)
                    .font(.title3)
                    .fixedSize(horizontal: false, vertical: true)
                ForEach(reply.citations, id: \.self) { CitationView(citation: $0) }
                ForEach(reply.sources, id: \.self) { s in
                    if let doc = store.document(s.documentID) {
                        CitationView(citation: Citation(quote: s.text, who: doc.author ?? "Documento", date: doc.date,
                                                        channel: .document(name: doc.name, id: doc.id)))
                    }
                }
            }

            ForEach(reply.actions, id: \.self) { action in
                if case .askDoctor(let q) = action {
                    Button { onAskDoctor(q) } label: {
                        Label(store.nextVisit.map { "Chiedilo al medico \($0.date?.itWeekday ?? "alla visita")" } ?? "Chiedilo al medico",
                              systemImage: "questionmark.bubble.fill")
                            .font(.subheadline.weight(.semibold))
                            .frame(minHeight: 32)
                    }
                    .buttonStyle(ChipButtonStyle())
                } else if action == .callDoctor {
                    CallDoctorButton()
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// «Chiama il medico»: per pareri e sintomi si chiama il medico di famiglia (nella demo è simulato).
private struct CallDoctorButton: View {
    @State private var ask = false
    @State private var called = false

    var body: some View {
        Button { ask = true } label: {
            Label(called ? "Chiamata simulata (demo)" : "Chiama \(Demo.doctorName)", systemImage: "phone.fill")
                .font(.subheadline.weight(.semibold))
                .frame(minHeight: 32)
        }
        .buttonStyle(.borderedProminent)
        .buttonBorderShape(.capsule)
        .tint(Color("BrandGreen"))
        .confirmationDialog("Chiamare il tuo medico?", isPresented: $ask, titleVisibility: .visible) {
            Button("Chiama \(Demo.doctorName)") { called = true }
            Button("Annulla", role: .cancel) {}
        } message: { Text("Medico di famiglia") }
    }
}
