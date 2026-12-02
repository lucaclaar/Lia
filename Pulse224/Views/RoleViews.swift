//
//  RoleViews.swift
//  Lia
//
//  «Chi sei?» al primo avvio e il pulsante per passare da Anna a Giulia nella demo.
//

import SwiftUI

/// Prima schermata: chi usa l'app. Da qui dipende tutto il resto.
struct RoleChooserView: View {
    let onChoose: (AppRole) -> Void

    var body: some View {
        VStack(spacing: 0) {
            VStack(spacing: 14) {
                Spacer(minLength: 24)
                LiaLogo(onDark: true, height: 96)
                Text("Il legame quotidiano")
                    .font(.title3)
                    .foregroundStyle(Theme.cream.opacity(0.85))
                Spacer(minLength: 24)
            }
            .frame(maxWidth: .infinity)
            .background(Theme.navy)

            VStack(alignment: .leading, spacing: 16) {
                Text("Chi sei?")
                    .font(.largeTitle.bold())
                    .foregroundStyle(Theme.navy)
                    .accessibilityAddTraits(.isHeader)
                RoleCard(title: "Uso Lia per me",
                         subtitle: "Ricordo visite, documenti e cosa ha detto il medico.",
                         tint: Theme.green) { onChoose(.paziente) }
                RoleCard(title: "Aiuto una persona cara",
                         subtitle: "Sono un caregiver: ricevo solo i promemoria che mi condivide.",
                         tint: Theme.navy) { onChoose(.caregiver) }
                Text("La demo usa due profili fittizi sullo stesso dispositivo.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
            .padding(24)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Theme.ground)
        }
        .background(Theme.ground)
        .ignoresSafeArea(edges: .top)
    }
}

private struct RoleCard: View {
    let title: String
    let subtitle: String
    let tint: Color
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 16) {
                PersonAvatar(tint: tint, size: 52)
                VStack(alignment: .leading, spacing: 3) {
                    Text(title).font(.headline).foregroundStyle(Theme.navy)
                    Text(subtitle).font(.subheadline).foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right").foregroundStyle(.tertiary)
            }
            .padding(16)
            .background(Theme.surface, in: .rect(cornerRadius: Theme.cardRadius))
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
    }
}

/// Chi è entrato nell'app, e passaggio all'altra (solo per la demo, un telefono per due).
struct RoleSwitchButton: View {
    @Environment(AppStore.self) private var store
    @AppStorage("role.v1") private var roleRaw = ""

    private var isCaregiver: Bool { roleRaw == AppRole.caregiver.rawValue }
    private var me: String { isCaregiver ? (store.caregiver?.name ?? "Giulia") : Demo.patientName }
    private var other: String { isCaregiver ? Demo.patientName : (store.caregiver?.name ?? "Giulia") }

    var body: some View {
        Menu {
            Section("Sei entrata come \(me)") {
                Button {
                    withAnimation { roleRaw = isCaregiver ? AppRole.paziente.rawValue : AppRole.caregiver.rawValue }
                } label: {
                    Label("Passa all'app di \(other)", systemImage: "arrow.left.arrow.right")
                }
                Button {
                    withAnimation { roleRaw = "" }
                } label: {
                    Label("Torna a «Chi sei?»", systemImage: "person.crop.circle.badge.questionmark")
                }
            }
        } label: {
            HStack(spacing: 6) {
                PersonAvatar(tint: isCaregiver ? Theme.navy : Theme.green, size: 28)
                Text(me).font(.subheadline.weight(.semibold)).foregroundStyle(Theme.navy)
            }
        }
        .accessibilityLabel("Sei \(me). Passa all'app di \(other)")
    }
}
