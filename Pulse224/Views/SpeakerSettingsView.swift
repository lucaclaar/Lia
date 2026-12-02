//
//  SpeakerSettingsView.swift
//  Lia
//
//  «Speaker di casa» — DEMO dell'associazione: cerca, trova, conferma il codice, collegato.
//  Una volta collegato resta sempre connesso: legge gli annunci (promemoria) e può fare da microfono.
//  Nessun marchio: si parla di "speaker di casa" in modo generico. Nella demo lo speaker è simulato
//  e l'audio esce da questo iPhone con la voce di Lia.
//

import SwiftUI

struct SpeakerSettingsView: View {
    @Environment(AppStore.self) private var store
    @AppStorage("speaker.alwaysOn") private var alwaysOn = true
    @AppStorage("speaker.announcements") private var announcements = true
    @AppStorage("speaker.microphone") private var microphone = true
    @State private var step: Step = .idle
    @State private var confirmUnlink = false
    @State private var voice = SpeechOutput()

    enum Step: Equatable { case idle, searching, found, pairing, done }

    private let speakerName = "Speaker del soggiorno"
    private let code = "4 8 2 1"

    var body: some View {
        @Bindable var store = store
        List {
            Section {
                HStack(spacing: 14) {
                    Image(systemName: "hifispeaker.fill")
                        .font(.title2)
                        .foregroundStyle(store.speakerLinked ? Theme.cream : Theme.navy)
                        .frame(width: 52, height: 52)
                        .background(store.speakerLinked ? Theme.green : Theme.cream, in: .circle)
                        .symbolEffect(.pulse, isActive: step == .searching)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(store.speakerLinked ? speakerName : "Speaker di casa").font(.headline)
                        Label(statusText, systemImage: store.speakerLinked ? "checkmark.circle.fill" : "circle.dashed")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(store.speakerLinked ? Theme.green : .secondary)
                    }
                }
                .padding(.vertical, 4)
                .accessibilityElement(children: .combine)
            } footer: {
                Text("Ascolta un promemoria dimostrativo dall’audio di questo dispositivo.")
            }

            if store.speakerLinked {
                linkedSections
            } else {
                pairingSection
            }
        }
        .navigationTitle("Speaker di casa")
        .inlineTitle()
        .animation(.snappy, value: step)
        .animation(.snappy, value: store.speakerLinked)
        .onDisappear { voice.stop() }
        .alert("Vuoi scollegare lo speaker?", isPresented: $confirmUnlink) {
            Button("Scollega", role: .destructive) {
                store.speakerLinked = false
                step = .idle
                Announce.say("Speaker scollegato")
            }
            Button("Annulla", role: .cancel) {}
        } message: {
            Text("Lo speaker non leggerà più i tuoi promemoria.")
        }
    }

    private var statusText: String {
        if store.speakerLinked { return alwaysOn ? "Collegato · sempre connesso" : "Collegato" }
        switch step {
        case .searching: return "Cerco speaker vicini…"
        case .found: return "Trovato uno speaker"
        case .pairing: return "Conferma il codice"
        default: return "Non collegato"
        }
    }

    // MARK: - Associazione (demo)

    @ViewBuilder private var pairingSection: some View {
        switch step {
        case .idle:
            Section {
                Button { search() } label: {
                    Label("Cerca uno speaker", systemImage: "magnifyingglass")
                }
            } footer: {
                Text("La demo simula la ricerca e l’associazione di uno speaker.")
            }
        case .searching:
            Section {
                HStack(spacing: 12) {
                    ProgressView()
                    Text("Cerco speaker vicini…").foregroundStyle(.secondary)
                }
            }
        case .found:
            Section("Speaker trovati") {
                Button { step = .pairing } label: {
                    HStack {
                        Label(speakerName, systemImage: "hifispeaker.fill")
                        Spacer()
                        Text("Collega").foregroundStyle(Theme.navy)
                    }
                }
            }
        case .pairing, .done:
            Section {
                VStack(spacing: 10) {
                    Text("Lo speaker sta dicendo questo codice:")
                        .foregroundStyle(.secondary)
                    Text(code)
                        .font(.system(.largeTitle, design: .rounded).weight(.bold))
                        .foregroundStyle(Theme.navy)
                        .accessibilityLabel("Codice 4 8 2 1")
                    Text("È lo stesso?").font(.headline)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 8)
                Button("Sì, collega") { confirm() }
                    .fontWeight(.semibold)
                Button("No, annulla", role: .cancel) { step = .idle }
            } header: {
                Text(speakerName)
            }
        }
    }

    private func search() {
        step = .searching
        Task {
            try? await Task.sleep(for: .seconds(1.6))
            if step == .searching { step = .found }
        }
    }

    private func confirm() {
        step = .done
        store.speakerLinked = true
        alwaysOn = true
        Announce.say("Speaker collegato")
        voice.speak("Ciao, sono Lia. Da adesso leggo qui i tuoi promemoria.")
    }

    // MARK: - Collegato

    @ViewBuilder private var linkedSections: some View {
        @Bindable var store = store
        Section {
            Toggle(isOn: $alwaysOn) { Label("Resta sempre collegato", systemImage: "link") }
            Toggle(isOn: $announcements) { Label("Annunci dei promemoria", systemImage: "megaphone.fill") }
            Toggle(isOn: $microphone) { Label("Usalo come microfono", systemImage: "mic.fill") }
        } footer: {
            Text(microphone
                 ? "Nella simulazione è abilitato anche l’uso dello speaker come microfono."
                 : "Nella simulazione è attiva soltanto la lettura degli avvisi.")
        }

        Section {
            Toggle("Lo speaker è condiviso con altri", isOn: $store.speakerShared)
        } footer: {
            Text(store.speakerShared
                 ? "Legge solo un avviso neutro («Hai un appuntamento domani»). I dettagli restano nell'app."
                 : "Legge il promemoria completo.")
        }

        Section {
            Button { announce() } label: {
                Label("Prova un annuncio", systemImage: "speaker.wave.2.fill")
            }
            .disabled(!announcements)
        }

        Section {
            Button(role: .destructive) { confirmUnlink = true } label: {
                Label("Scollega lo speaker", systemImage: "xmark.circle")
            }
        }
    }

    private func announce() {
        let text: String
        if store.speakerShared {
            text = "Buongiorno. Hai un appuntamento domani. Apri Lia per i dettagli."
        } else if let visit = store.speakerAgenda.nextVisit {
            text = "Buongiorno \(Demo.patientName). Ricorda: \(visit.title.lowercasedFirst), \(visit.whenText)."
        } else {
            text = "Buongiorno. Oggi non hai appuntamenti."
        }
        voice.speak(text)
    }
}
