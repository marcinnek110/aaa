import Foundation
import UIKit
import UserNotifications
import BackgroundTasks

// MARK: - Jedno sprawdzenie (wspólne dla trybu na ekranie i w tle)

struct CheckResult {
    let matching: [ExamSlot]
    let new: [ExamSlot]
    let raw: String
}

enum Checker {
    private static let previousKey = "previousSlotIds"

    static func run(settings s: SettingsSnapshot, token: String) async throws -> CheckResult {
        guard !s.wordId.isEmpty else { throw InfoCarError.missingSettings("Wybierz ośrodek WORD.") }
        let now = Date()
        let end = Calendar.current.date(bySettingHour: 23, minute: 59, second: 59, of: s.deadline) ?? s.deadline
        guard end > now else { throw InfoCarError.missingSettings("Data „najpóźniej do” jest w przeszłości.") }

        let result = try await InfoCarClient.schedule(
            token: token, wordId: s.wordId, category: s.category, from: now, to: end
        )
        let matching = result.slots
            .filter { $0.type == s.examType && $0.places > 0 && $0.date >= now && $0.date <= end }
            .sorted { $0.date < $1.date }

        // Nowy = nie było go w poprzednim sprawdzeniu (termin zwolniony ponownie też powiadomi).
        let previous = Set(UserDefaults.standard.stringArray(forKey: previousKey) ?? [])
        let new = matching.filter { !previous.contains($0.id) }
        UserDefaults.standard.set(matching.map(\.id), forKey: previousKey)

        return CheckResult(matching: matching, new: new, raw: result.raw)
    }

    static func resetMemory() {
        UserDefaults.standard.removeObject(forKey: previousKey)
    }
}

// MARK: - Powiadomienia

enum Notifier {
    static func requestPermission() async {
        _ = try? await UNUserNotificationCenter.current()
            .requestAuthorization(options: [.alert, .sound, .badge])
    }

    static func notify(title: String, body: String) async {
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        content.sound = .default
        let req = UNNotificationRequest(identifier: UUID().uuidString, content: content, trigger: nil)
        try? await UNUserNotificationCenter.current().add(req)
    }

    static func notifySlots(_ slots: [ExamSlot]) async {
        guard let first = slots.first else { return }
        let more = slots.count > 1 ? " (+\(slots.count - 1) kolejnych)" : ""
        await notify(
            title: "Wolny termin – \(first.type.label.lowercased())",
            body: Formatters.slot(first.date) + more
        )
    }
}

// MARK: - Sprawdzanie, gdy aplikacja jest otwarta

@MainActor
final class MonitorService: ObservableObject {
    @Published private(set) var isRunning = false
    @Published private(set) var isChecking = false
    @Published private(set) var lastCheck: Date?
    @Published private(set) var lastError: String?
    @Published private(set) var slots: [ExamSlot] = []
    @Published private(set) var raw = ""

    private var loop: Task<Void, Never>?

    func start(settings: AppSettings) {
        guard loop == nil else { return }
        isRunning = true
        UIApplication.shared.isIdleTimerDisabled = settings.keepScreenOn
        loop = Task {
            while !Task.isCancelled {
                await checkNow(settings: settings)
                // Mały losowy rozrzut, żeby nie pytać serwera idealnie co do sekundy.
                let seconds = Double(max(30, settings.interval)) + Double.random(in: 0...5)
                try? await Task.sleep(for: .seconds(seconds))
            }
        }
    }

    func stop() {
        loop?.cancel()
        loop = nil
        isRunning = false
        UIApplication.shared.isIdleTimerDisabled = false
    }

    func checkNow(settings: AppSettings) async {
        guard !isChecking else { return }
        guard let token = TokenStore.load() else {
            lastError = "Zaloguj się do info-car."
            stop()
            return
        }
        isChecking = true
        defer { isChecking = false }

        do {
            let r = try await Checker.run(settings: settings.snapshot, token: token)
            slots = r.matching
            raw = r.raw
            lastError = nil
            lastCheck = Date()
            if !r.new.isEmpty { await Notifier.notifySlots(r.new) }
        } catch InfoCarError.unauthorized {
            lastError = InfoCarError.unauthorized.errorDescription
            await Notifier.notify(title: "Sesja info-car wygasła", body: "Otwórz aplikację i zaloguj się ponownie.")
            stop()
        } catch {
            lastError = error.localizedDescription
            lastCheck = Date()
        }
    }
}

// MARK: - Sprawdzanie w tle (best effort – iOS decyduje kiedy)

enum BackgroundRefresh {
    /// Musi być wpisany w Info.plist → "Permitted background task scheduler identifiers".
    static let taskId = "pl.wolnytermin.refresh"

    static func schedule() {
        guard AppSettings.storedBackgroundEnabled else { return }
        let req = BGAppRefreshTaskRequest(identifier: taskId)
        req.earliestBeginDate = Date(timeIntervalSinceNow: 15 * 60)
        try? BGTaskScheduler.shared.submit(req)
    }

    static func handle() async {
        schedule() // zaplanuj kolejne
        guard AppSettings.storedBackgroundEnabled, let token = TokenStore.load() else { return }
        do {
            let r = try await Checker.run(settings: AppSettings.storedSnapshot(), token: token)
            if !r.new.isEmpty { await Notifier.notifySlots(r.new) }
        } catch InfoCarError.unauthorized {
            await Notifier.notify(title: "Sesja info-car wygasła", body: "Otwórz aplikację i zaloguj się ponownie.")
        } catch {
            // W tle ignorujemy pozostałe błędy – spróbujemy następnym razem.
        }
    }
}
