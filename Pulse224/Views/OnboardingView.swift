//
//  OnboardingView.swift
//  Pulse
//
//  Tre schermate brevi, in stile app Apple:
//  1. Benvenuta: cosa fa l'app.
//  2. Prima di iniziare: informativa breve (tutto sul dispositivo, non è un medico, 112, è un'AI).
//  3. Notifiche: perché servono, prima dell'avviso di sistema. Si può dire «Non ora».
//  Nessun account, nessun dato inviato: le scelte restano su questo iPhone.
//

import SwiftUI

struct OnboardingView: View {
    let onFinish: () -> Void
    @Environment(AppStore.self) private var store
    @State private var page = 0
    @State private var showPolicy = false

    var body: some View {
        ZStack {
            switch page {
            case 0:
                OnboardingPage(
                    icon: "waveform", iconTint: Theme.navy,
                    title: "Benvenuta in Lia",
                    rows: [
                        .init(icon: "waveform", tint: Theme.navy, title: "Chiedi a voce o per iscritto",
                              text: "Ti rispondo e ti mostro sempre da quale documento viene l'informazione."),
                        .init(icon: "doc.viewfinder", tint: Theme.navy, title: "Carica promemoria e referti",
                              text: "Trovo date e cose da fare. Sei tu a decidere cosa mettere in agenda."),
                        .init(icon: "person.2.fill", tint: Theme.green, title: "Fatti aiutare",
                              text: "Chi scegli riceve solo i promemoria che decidi di condividere."),
                    ],
                    note: "Documenti e conversazioni restano su questo dispositivo.",
                    primary: "Continua",
                    onPrimary: { next() }
                )
                .transition(.push(from: .trailing))
            case 1:
                OnboardingPage(
                    icon: "lock.shield.fill", iconTint: Theme.navy,
                    title: "Prima di iniziare",
                    rows: [
                        .init(icon: "lock.fill", tint: Theme.navy, title: "Resta su questo dispositivo",
                              text: "Funziona sul dispositivo, anche senza internet. Nessun account, nessuna pubblicità."),
                        .init(icon: "stethoscope", tint: Theme.navy, title: "Non sostituisce il medico",
                              text: "Non fa diagnosi e non interpreta esami. Per i dubbi: medico, farmacista o SSN."),
                        .init(icon: "phone.fill", tint: .red, title: "In emergenza chiama il 112",
                              text: "L'app non riconosce le emergenze e non chiama i soccorsi."),
                        .init(icon: "sparkles", tint: Theme.navy, title: "Parli con un'intelligenza artificiale",
                              text: "Può sbagliare: per questo ti mostro sempre la frase originale e chi l'ha detta."),
                    ],
                    link: "Leggi l'informativa completa",
                    onLink: { showPolicy = true },
                    primary: "Ho capito",
                    onPrimary: { next() }
                )
                .transition(.push(from: .trailing))
            default:
                OnboardingPage(
                    icon: "bell.badge.fill", iconTint: .red,
                    title: "Non perdere un promemoria",
                    rows: [
                        .init(icon: "calendar.badge.clock", tint: Theme.navy, title: "Prima di ogni visita",
                              text: "Ti avviso il giorno prima e quando c'è qualcosa da preparare."),
                        .init(icon: "eye.slash.fill", tint: .gray, title: "Niente dettagli sulla schermata di blocco",
                              text: "Vedrai solo «Domani hai un appuntamento». I dettagli sono nell'app."),
                        .init(icon: "bell", tint: Theme.green, title: "Promemoria locali",
                              text: "I promemoria vengono programmati su questo dispositivo."),
                    ],
                    primary: "Attiva le notifiche",
                    secondary: "Non ora",
                    onPrimary: {
                        Task {
                            await LocalReminders.requestPermission()
                            await LocalReminders.reschedule(from: store)
                            onFinish()
                        }
                    },
                    onSecondary: onFinish
                )
                .transition(.push(from: .trailing))
            }
        }
        .animation(.snappy, value: page)
        .sheet(isPresented: $showPolicy) { PrivacyPolicyView() }
    }

    private func next() { page += 1 }
}

/// Una pagina di benvenuto in stile Apple: icona, titolo, righe con simbolo, pulsante in basso.
struct OnboardingPage: View {
    struct Row: Identifiable {
        let id = UUID()
        let icon: String
        let tint: Color
        let title: String
        let text: String
    }

    var icon: String?
    var iconTint: Color = Theme.navy
    var avatar: String? = nil
    let title: String
    let rows: [Row]
    var note: String? = nil
    var link: String? = nil
    var onLink: () -> Void = {}
    let primary: String
    var secondary: String? = nil
    let onPrimary: () -> Void
    var onSecondary: () -> Void = {}

    var body: some View {
        ScrollView {
                VStack(spacing: 24) {
                    if let avatar {
                        Text(avatar)
                            .font(.largeTitle.weight(.semibold))
                            .foregroundStyle(.white)
                            .frame(width: 72, height: 72)
                            .background(.gray.gradient, in: .circle)
                            .accessibilityHidden(true)
                    } else if let icon {
                        Image(systemName: icon)
                            .font(.system(size: 52, weight: .semibold))
                            .foregroundStyle(iconTint)
                            .accessibilityHidden(true)
                    }
                    Text(title)
                        .font(.largeTitle.bold())
                        .multilineTextAlignment(.center)
                        .accessibilityAddTraits(.isHeader)

                    VStack(alignment: .leading, spacing: 18) {
                        ForEach(rows) { row in
                            HStack(alignment: .top, spacing: 16) {
                                Image(systemName: row.icon)
                                    .font(.title2)
                                    .foregroundStyle(row.tint)
                                    .frame(width: 36)
                                    .accessibilityHidden(true)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(row.title).font(.headline)
                                    Text(row.text)
                                        .font(.subheadline)
                                        .foregroundStyle(.secondary)
                                        .fixedSize(horizontal: false, vertical: true)
                                }
                            }
                            .accessibilityElement(children: .combine)
                        }
                    }
                }
                .padding(.horizontal, 32)
                .padding(.top, 36)
                .padding(.bottom, 24)
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            VStack(spacing: 14) {
                if let note {
                    Text(note)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                }
                if let link {
                    Button(link, action: onLink).font(.subheadline)
                }
                Button(action: onPrimary) {
                    Text(primary)
                        .font(.headline)
                        .frame(maxWidth: .infinity, minHeight: 36)
                }
                .buttonStyle(.borderedProminent)
                .buttonBorderShape(.capsule)
                .controlSize(.large)
                if let secondary {
                    Button(secondary, action: onSecondary)
                        .font(.body)
                        .frame(minHeight: 44)
                }
            }
            .padding(.horizontal, 24)
            .padding(.top, 12)
            .padding(.bottom, 16)
            .background(Theme.ground)
        }
        .background(Theme.ground)
    }
}

/// Informativa completa, scritta in modo semplice. Tutto è sul dispositivo.
struct PrivacyPolicyView: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                Section("Elaborazione locale") {
                    Text("Documenti, foto, voce e conversazioni sono elaborati su questo dispositivo. Usa soltanto dati fittizi durante la demo.")
                }
                Section("Condivisione nella demo") {
                    Text("Anna e Giulia usano due profili sullo stesso dispositivo. La demo mostra quali promemoria vedrebbe il caregiver.")
                }
                Section("Cosa non facciamo") {
                    Text("Niente account, pubblicità, profilazione o vendita di dati. I tuoi dati non servono ad addestrare modelli di intelligenza artificiale.")
                }
                Section("I tuoi diritti") {
                    Text("Puoi cambiare le scelte di condivisione dalla scheda Caregiver e ripristinare lo stato iniziale dalle impostazioni.")
                }
                Section("Limiti") {
                    Text("Lia non è un dispositivo medico: non fa diagnosi, non interpreta esami e non dà indicazioni su farmaci, integratori o vaccini. Per dubbi sulla salute: medico, farmacista o servizi del SSN. Per le emergenze: 112.")
                }
                Section {
                } footer: {
                    Text("Prototipo non commerciale per il Long Life Hack. Tutti i dati sono fittizi.")
                }
            }
            .navigationTitle("Informativa")
            .inlineTitle()
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Fine") { dismiss() } }
            }
        }
    }
}
