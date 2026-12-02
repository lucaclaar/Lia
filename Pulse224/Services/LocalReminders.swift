//
//  LocalReminders.swift
//  Pulse
//
//  Promemoria con notifiche LOCALI: le programma questo iPhone, non passano da nessun server.
//  Il testo è neutro: sulla schermata di blocco non compaiono dettagli sulla salute.
//

import Foundation
import UserNotifications

/// Mostra le notifiche anche con l'app aperta (serve nella demo: Anna e Giulia sono sullo stesso telefono).
final class NotificationPresenter: NSObject, UNUserNotificationCenterDelegate {
    static let shared = NotificationPresenter()
    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification) async -> UNNotificationPresentationOptions {
        [.banner, .list, .sound]
    }
}

enum LocalReminders {
    static let neutralTitle = "Lia"
    private static let reminderPrefix = "agenda."
    private static let demoIdentifier = "demo"

    /// Chiede il permesso. Se la persona dice no, l'app funziona lo stesso.
    @discardableResult
    static func requestPermission() async -> Bool {
        (try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge])) ?? false
    }

    /// Riprogramma i promemoria a partire dall'agenda: il giorno prima di ogni visita alle 18
    /// e la mattina delle attività da fare.
    @MainActor
    static func reschedule(from store: AppStore) async {
        let center = UNUserNotificationCenter.current()
        let settings = await center.notificationSettings()
        guard settings.authorizationStatus == .authorized || settings.authorizationStatus == .provisional else { return }
        let pending = await center.pendingNotificationRequests()
        guard !Task.isCancelled else { return }
        let oldReminders = pending.map(\.identifier).filter { $0.hasPrefix(reminderPrefix) }
        center.removePendingNotificationRequests(withIdentifiers: oldReminders)

        for item in store.items where item.status != .fatto && store.isSynthetic(item) {
            guard !Task.isCancelled else { return }
            guard let date = item.date else { continue }
            let (fire, body): (Date?, String) = item.kind == .visita
                ? (Demo.calendar.date(byAdding: .day, value: -1, to: Demo.calendar.date(bySettingHour: 18, minute: 0, second: 0, of: date) ?? date),
                   "Domani hai un appuntamento. Apri per i dettagli.")
                : (Demo.calendar.date(bySettingHour: 9, minute: 0, second: 0, of: date),
                   "Hai una cosa da preparare. Apri per vederla.")
            guard let fire, fire > .now else { continue }

            let content = UNMutableNotificationContent()
            content.title = neutralTitle
            content.body = body
            content.sound = .default
            let comps = Demo.calendar.dateComponents([.timeZone, .year, .month, .day, .hour, .minute], from: fire)
            let trigger = UNCalendarNotificationTrigger(dateMatching: comps, repeats: false)
            try? await center.add(UNNotificationRequest(identifier: reminderPrefix + item.id.uuidString, content: content, trigger: trigger))
        }
    }

    /// Avviso immediato all'altra persona (demo su un solo telefono: arriva su questo iPhone).
    static func notify(role: AppRole) {
        let content = UNMutableNotificationContent()
        content.title = role == .caregiver ? "Lia · per Giulia" : "Lia · per Anna"
        content.body = "Hai un aggiornamento. Apri Lia per vederlo."
        content.sound = .default
        content.threadIdentifier = role.rawValue
        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: 1, repeats: false)
        UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: UUID().uuidString, content: content, trigger: trigger))
    }

    /// Per la demo: un promemoria di prova tra pochi secondi.
    static func sendDemo() async -> Bool {
        let content = UNMutableNotificationContent()
        content.title = neutralTitle
        content.body = "Domani hai un appuntamento. Apri per i dettagli."
        content.sound = .default
        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: 5, repeats: false)
        do {
            try await UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: demoIdentifier, content: content, trigger: trigger))
            return true
        } catch {
            return false
        }
    }

    static func clearDemoNotifications() {
        let center = UNUserNotificationCenter.current()
        center.removeAllPendingNotificationRequests()
        center.removeAllDeliveredNotifications()
    }
}
