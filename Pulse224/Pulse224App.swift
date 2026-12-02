//
//  Pulse
//  Pulse224
//
//  Prototipo non commerciale per il Long Life Hack (Beautiful Hack 2026).
//  Tutti i dati sono fittizi.
//

import SwiftUI
import UserNotifications

@main
struct LiaApp: App {
    @State private var store: AppStore

    init() {
        UNUserNotificationCenter.current().delegate = NotificationPresenter.shared
        #if DEBUG
        _store = State(initialValue: ProcessInfo.processInfo.arguments.contains("--lia-ui-test") ? AppStore() : .shared)
        #else
        _store = State(initialValue: .shared)
        #endif
    }

    var body: some Scene {
        WindowGroup("Lia") {
            ContentView()
                .environment(store)
                #if os(macOS)
                .frame(minWidth: 420, minHeight: 660)
                #endif
        }
        #if os(macOS)
        .defaultSize(width: 520, height: 760)
        #endif
    }
}
