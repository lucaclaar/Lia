//
//  CrisisSupport.swift
//  Lia
//
//  Si mostra quando la persona parla di farsi del male, di suicidio o di voler morire.
//  Niente consigli e niente diagnosi: solo persone vere da chiamare, subito.
//

import SwiftUI

struct CrisisSupportCard: View {
    @Environment(\.openURL) private var openURL

    private static let green = Color(red: 0x56 / 255, green: 0xC1 / 255, blue: 0xA3 / 255)

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 12) {
                Image(systemName: "heart.fill")
                    .font(.title2)
                    .foregroundStyle(Self.green)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Possiamo aiutarti")
                        .font(.title3.bold())
                        .accessibilityAddTraits(.isHeader)
                    Text("Parla con qualcuno oggi stesso")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
            }

            VStack(alignment: .leading, spacing: 4) {
                Text("Samaritans Onlus").font(.headline)
                Label("Orari: 13–22", systemImage: "clock")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            .accessibilityElement(children: .combine)

            Button {
                if let url = URL(string: "tel:0677208977") { openURL(url) }
            } label: {
                Label("Chiama \(AssistantEngine.samaritansNumber)", systemImage: "phone.fill")
                    .font(.headline)
                    .frame(maxWidth: .infinity, minHeight: 32)
            }
            .buttonStyle(.borderedProminent)
            .buttonBorderShape(.capsule)
            .controlSize(.large)
            .tint(Self.green)
            .accessibilityLabel("Chiama Samaritans, 06 77 20 89 77")

            Link(destination: AssistantEngine.samaritansURL) {
                Label("Sito web ufficiale", systemImage: "safari")
                    .font(.subheadline.weight(.semibold))
                    .frame(maxWidth: .infinity, minHeight: 28)
            }
            .buttonStyle(.bordered)
            .buttonBorderShape(.capsule)
            .tint(Color("BrandGreen"))
            .accessibilityHint("Apre il sito di Samaritans Onlus")

            Divider()

            Text("Se sei in pericolo adesso")
                .font(.subheadline)
                .foregroundStyle(.secondary)
            Button {
                if let url = URL(string: "tel:112") { openURL(url) }
            } label: {
                Label("Chiama il 112", systemImage: "sos")
                    .font(.headline)
                    .frame(maxWidth: .infinity, minHeight: 32)
            }
            .buttonStyle(.borderedProminent)
            .buttonBorderShape(.capsule)
            .controlSize(.large)
            .tint(.red)
            .accessibilityLabel("Chiama il numero di emergenza 112")
        }
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.regularMaterial, in: .rect(cornerRadius: 24))
        .accessibilityElement(children: .contain)
    }
}

#Preview {
    CrisisSupportCard().padding()
}
