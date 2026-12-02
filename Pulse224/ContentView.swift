//
//  ContentView.swift
//  Lia
//
//  Primo avvio: «Chi sei?» (paziente o caregiver). Poi l'app giusta per ciascuno.
//  Demo: un solo telefono, si passa da Anna a Giulia con il pulsante in alto a sinistra.
//

import SwiftUI

struct ContentView: View {
    enum TabID: Hashable { case oggi, chat, archivio, persone, voce }

    @Environment(AppStore.self) private var store
    @Environment(\.scenePhase) private var scenePhase
    @AppStorage("onboardingDone.v1") private var onboardingDone = false
    @AppStorage("role.v1") private var roleRaw = ""
    @State private var tab: TabID = .oggi

    private var role: AppRole? { AppRole(rawValue: roleRaw) }

    var body: some View {
        Group {
            switch role {
            case nil:
                RoleChooserView { roleRaw = $0.rawValue }
            case .paziente?:
                if onboardingDone { patientApp } else {
                    OnboardingView { withAnimation { onboardingDone = true } }
                }
            case .caregiver?:
                CaregiverRootView()
            }
        }
        .animation(.snappy, value: roleRaw)
        .preferredColorScheme(.light)
        .tint(Theme.navy)
        .onAppear {
            #if DEBUG
            // Solo per provare le schermate: -demoTab chat|archivio|persone, -demoRole paziente|caregiver
            if let r = UserDefaults.standard.string(forKey: "demoRole") { roleRaw = r }
            switch UserDefaults.standard.string(forKey: "demoTab") {
            case "chat": tab = .chat
            case "archivio": tab = .archivio
            case "persone": tab = .persone
            default: break
            }
            #endif
        }
        .onChange(of: scenePhase, initial: true) { _, phase in
            if phase == .active, let role { store.markSeen(role) }
        }
        .onChange(of: roleRaw) { _, _ in if let role { store.markSeen(role) } }
        .task(id: store.items) { await LocalReminders.reschedule(from: store) }
    }

    private var patientApp: some View {
        TabView(selection: $tab) {
            Tab("Oggi", systemImage: "house.fill", value: .oggi) {
                TodayView()
            }
            Tab("Chat", systemImage: "bubble.left.and.bubble.right.fill", value: .chat) {
                NavigationStack {
                    AssistantView()
                        .toolbar { ToolbarItem(placement: .liaLeading) { RoleSwitchButton() } }
                        .pulseRoutes()
                }
            }
            Tab("Archivio", systemImage: "doc.text.fill", value: .archivio) {
                DocumentsView()
            }
            Tab("Caregiver", systemImage: "person.2.fill", value: .persone) {
                PeopleView()
            }
        }
    }
}

#Preview {
    ContentView().environment(AppStore())
}
