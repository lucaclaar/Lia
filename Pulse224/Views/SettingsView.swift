//
//  SettingsView.swift
//  Pulse224
//
//  Impostazioni dell’assistente e della demo.
//

import AVFoundation
import SwiftUI

struct SettingsView: View {
    @Environment(AppStore.self) private var store
    @AppStorage("caregiverOnboardingDone.v1") private var caregiverOnboardingDone = false
    @State private var confirmReset = false
    @State private var notificationStatus: String?

    var body: some View {
        @Bindable var store = store
        Form {
            Section {
                Toggle(isOn: $store.speakReplies) {
                    Label { Text("Leggi le risposte ad alta voce") } icon: { IconTile(systemImage: "speaker.wave.2.fill", tint: Theme.navy) }
                }
                    .frame(minHeight: 44)
                NavigationLink {
                    VoicePickerView()
                } label: {
                    LabeledContent {
                        Text(PulseVoices.currentName)
                    } label: {
                        Label { Text("Voce dell'assistente") } icon: { IconTile(systemImage: "waveform", tint: Theme.navy) }
                    }
                }
                .frame(minHeight: 44)
                LabeledContent {
                    Text(OnDeviceAI.shared.statusText)
                } label: {
                    Label { Text("Intelligenza artificiale") } icon: { IconTile(systemImage: "sparkles", tint: Theme.navy) }
                }
                .frame(minHeight: 44)
            } header: {
                Text("Assistente")
            } footer: {
                Text("L'assistente cerca risposte nella tua agenda e nei documenti. Se disponibile, il modello locale lo aiuta a capire la domanda.")
            }

            Section("Speaker dimostrativo") {
                NavigationLink(value: TodayRoute.speaker) {
                    HStack(spacing: 12) {
                        IconTile(systemImage: "hifispeaker.fill")
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Prova uno speaker di casa")
                            Text(store.speakerLinked ? "Associato nella demo" : "Da configurare")
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                        }
                    }
                    .frame(minHeight: 44)
                    .accessibilityElement(children: .combine)
                }
            }

            Section {
                Button {
                    Task {
                        if await LocalReminders.requestPermission(), await LocalReminders.sendDemo() {
                            notificationStatus = "Il promemoria di prova arriverà tra 5 secondi."
                        } else {
                            notificationStatus = "Notifiche non disponibili. Verifica le autorizzazioni di Lia."
                        }
                    }
                } label: {
                    Label("Prova un promemoria", systemImage: "bell.badge")
                        .frame(minHeight: 44)
                }
                if let notificationStatus {
                    Text(notificationStatus).font(.footnote).foregroundStyle(.secondary)
                }
                Button("Ripristina i dati della demo", role: .destructive) { confirmReset = true }
                    .frame(minHeight: 44)
            } header: {
                Text("Demo")
            } footer: {
                Text("Riporta documenti, agenda e richieste allo stato iniziale.")
            }

            Section("Informazioni") {
                Text("Lia è un prototipo non commerciale realizzato per il Long Life Hack.")
                Text("Profili, documenti, appuntamenti e persone sono fittizi. Nessun dato sanitario reale.")
                Text("L'assistente informa, ricorda e mette in contatto. Non fa diagnosi, non interpreta sintomi o valori e non dà indicazioni su farmaci, integratori o vaccini.")
                Text("Per dubbi sulla salute: medico, farmacista o servizi del SSN. Per le emergenze: 112.")
            }
            .font(.callout)
        }
        .navigationTitle("Impostazioni")
        .alert("Vuoi ripristinare i dati della demo?", isPresented: $confirmReset) {
            Button("Ripristina", role: .destructive) {
                store.reset()
                caregiverOnboardingDone = false
                notificationStatus = nil
                Announce.say("Dati della demo ripristinati")
            }
            Button("Annulla", role: .cancel) {}
        }
    }
}

/// Scelta della voce: solo voci italiane che funzionano sul dispositivo.
struct VoicePickerView: View {
    @AppStorage(PulseVoices.preferenceKey) private var selectedID = ""
    @State private var speaker = SpeechOutput()

    private let sample = "Ciao Anna. Il 15 marzo 2022 il dottor Rossi ha scritto: «Ripetere la radiografia tra 12 mesi.»"

    var body: some View {
        let voices = PulseVoices.italian
        let current = PulseVoices.usesNeural ? PulseVoices.neuralID : PulseVoices.current?.identifier
        List {
            if NeuralSpeaker.isAvailable {
                Section {
                    Button {
                        selectedID = PulseVoices.neuralID
                        speaker.speak(sample)
                    } label: {
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Paola").foregroundStyle(.primary)
                                Text("Neurale · integrata in Lia").font(.subheadline).foregroundStyle(.secondary)
                            }
                            Spacer()
                            if current == PulseVoices.neuralID {
                                Image(systemName: "checkmark").foregroundStyle(Theme.navy).fontWeight(.semibold)
                            }
                        }
                        .frame(minHeight: 44)
                        .contentShape(.rect)
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(current == PulseVoices.neuralID ? .isSelected : [])
                } header: {
                    Text("Voce di Lia")
                } footer: {
                    Text("Voce naturale inclusa nell'app. Funziona su questo iPhone, anche senza internet: il testo non viene inviato a nessuno.")
                }
            }
            Section {
                ForEach(voices, id: \.identifier) { v in
                    HStack {
                        Button {
                            selectedID = v.identifier
                            speaker.speak(sample)
                        } label: {
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(v.name).foregroundStyle(.primary)
                                    Text(PulseVoices.qualityLabel(v)).font(.subheadline).foregroundStyle(.secondary)
                                }
                                Spacer()
                                if v.identifier == current {
                                    Image(systemName: "checkmark").foregroundStyle(Theme.navy).fontWeight(.semibold)
                                }
                            }
                            .frame(minHeight: 44)
                            .contentShape(.rect)
                        }
                        .buttonStyle(.plain)
                        .accessibilityAddTraits(v.identifier == current ? .isSelected : [])
                        .accessibilityHint("Sceglie questa voce e fa sentire un esempio")
                    }
                }
            } header: {
                Text("Voci del sistema")
            } footer: {
                Text("Tocca una voce per sceglierla e ascoltarla. Funzionano su questo iPhone, anche senza internet.")
            }

            if !PulseVoices.hasNaturalVoice && !NeuralSpeaker.isAvailable {
                Section {
                    Label {
                        Text("Per una voce molto più naturale scarica una voce **Premium**: Impostazioni › Accessibilità › Contenuti letti › Voci › Italiano.")
                            .fixedSize(horizontal: false, vertical: true)
                    } icon: {
                        Image(systemName: "arrow.down.circle.fill").foregroundStyle(Theme.navy)
                    }
                } header: {
                    Text("Voce più naturale")
                }
            }
        }
        .navigationTitle("Voce")
        .onDisappear { speaker.stop() }
    }
}
