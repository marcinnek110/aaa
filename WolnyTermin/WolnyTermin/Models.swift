import Foundation

enum ExamType: String, CaseIterable, Identifiable, Codable {
    case practice
    case theory

    var id: String { rawValue }
    var label: String { self == .practice ? "Praktyka" : "Teoria" }
}

struct WordCenter: Identifiable, Hashable, Decodable {
    let id: String
    let name: String

    private enum CodingKeys: String, CodingKey { case id, name }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        if let i = try? c.decode(Int.self, forKey: .id) {
            id = String(i)
        } else {
            id = try c.decode(String.self, forKey: .id)
        }
        name = (try? c.decode(String.self, forKey: .name)) ?? "WORD \(id)"
    }
}

struct ExamSlot: Identifiable, Hashable {
    let id: String
    let date: Date
    let places: Int
    let type: ExamType
}

enum Formatters {
    static func slot(_ date: Date) -> String {
        date.formatted(
            .dateTime.weekday(.wide).day().month(.wide).hour().minute()
                .locale(Locale(identifier: "pl_PL"))
        )
    }
}

// MARK: - Ustawienia (zapisywane w UserDefaults)

struct SettingsSnapshot {
    let wordId: String
    let category: String
    let examType: ExamType
    let deadline: Date
}

final class AppSettings: ObservableObject {
    static let categories = ["AM", "A1", "A2", "A", "B1", "B", "BE", "C1", "C", "C1E", "CE", "D1", "D", "D1E", "DE", "T"]

    private enum Key {
        static let wordId = "wordId"
        static let wordName = "wordName"
        static let category = "category"
        static let examType = "examType"
        static let deadline = "deadline"
        static let interval = "interval"
        static let keepScreenOn = "keepScreenOn"
        static let backgroundEnabled = "backgroundEnabled"
    }

    private static var d: UserDefaults { .standard }

    @Published var wordId: String { didSet { Self.d.set(wordId, forKey: Key.wordId) } }
    @Published var wordName: String { didSet { Self.d.set(wordName, forKey: Key.wordName) } }
    @Published var category: String { didSet { Self.d.set(category, forKey: Key.category) } }
    @Published var examType: ExamType { didSet { Self.d.set(examType.rawValue, forKey: Key.examType) } }
    @Published var deadline: Date { didSet { Self.d.set(deadline.timeIntervalSince1970, forKey: Key.deadline) } }
    /// Co ile sekund sprawdzać (gdy aplikacja jest otwarta).
    @Published var interval: Int { didSet { Self.d.set(interval, forKey: Key.interval) } }
    @Published var keepScreenOn: Bool { didSet { Self.d.set(keepScreenOn, forKey: Key.keepScreenOn) } }
    @Published var backgroundEnabled: Bool { didSet { Self.d.set(backgroundEnabled, forKey: Key.backgroundEnabled) } }

    init() {
        let d = Self.d
        wordId = d.string(forKey: Key.wordId) ?? ""
        wordName = d.string(forKey: Key.wordName) ?? ""
        category = d.string(forKey: Key.category) ?? "B"
        examType = ExamType(rawValue: d.string(forKey: Key.examType) ?? "") ?? .practice
        deadline = Self.storedDeadline()
        interval = d.object(forKey: Key.interval) as? Int ?? 60
        keepScreenOn = d.object(forKey: Key.keepScreenOn) as? Bool ?? true
        backgroundEnabled = d.object(forKey: Key.backgroundEnabled) as? Bool ?? true
    }

    var snapshot: SettingsSnapshot {
        SettingsSnapshot(wordId: wordId, category: category, examType: examType, deadline: deadline)
    }

    /// Odczyt bez tworzenia obiektu – używany przez zadanie w tle.
    static func storedSnapshot() -> SettingsSnapshot {
        SettingsSnapshot(
            wordId: d.string(forKey: Key.wordId) ?? "",
            category: d.string(forKey: Key.category) ?? "B",
            examType: ExamType(rawValue: d.string(forKey: Key.examType) ?? "") ?? .practice,
            deadline: storedDeadline()
        )
    }

    static var storedBackgroundEnabled: Bool {
        d.object(forKey: Key.backgroundEnabled) as? Bool ?? true
    }

    private static func storedDeadline() -> Date {
        if let t = d.object(forKey: Key.deadline) as? Double { return Date(timeIntervalSince1970: t) }
        return Calendar.current.date(byAdding: .day, value: 30, to: Date()) ?? Date()
    }
}
