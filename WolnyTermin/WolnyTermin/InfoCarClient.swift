import Foundation

/// Klient nieoficjalnego API info-car.pl.
///
/// UWAGA: info-car nie publikuje API. Adresy i format poniżej odpowiadają temu,
/// co wysyła ich strona – mogą się zmienić. Jeśli coś przestanie działać,
/// zaloguj się na info-car.pl w przeglądarce na komputerze, otwórz
/// Narzędzia deweloperskie → Sieć (Network), wejdź w zapisy na egzamin
/// i porównaj adres, metodę i treść zapytania z tymi stałymi.
enum InfoCarClient {
    static let baseURL = URL(string: "https://info-car.pl")!
    static let loginPage = URL(string: "https://info-car.pl/new/")!
    static let bookingPage = URL(string: "https://info-car.pl/new/")!

    static let wordCentersPath = "/api/word/word-centers"
    static let schedulePath = "/api/word/word-centers/exam-schedule"
    static let scheduleMethod = "PUT"

    // MARK: Lista ośrodków

    static func wordCenters(token: String) async throws -> [WordCenter] {
        var req = request(path: wordCentersPath, token: token)
        req.httpMethod = "GET"
        let data = try await send(req)
        let decoder = JSONDecoder()
        if let r = try? decoder.decode(WordCentersResponse.self, from: data), let words = r.words {
            return words.sorted { $0.name.localizedCompare($1.name) == .orderedAscending }
        }
        if let arr = try? decoder.decode([WordCenter].self, from: data) {
            return arr.sorted { $0.name.localizedCompare($1.name) == .orderedAscending }
        }
        throw InfoCarError.decoding(preview(data))
    }

    // MARK: Harmonogram egzaminów

    static func schedule(
        token: String, wordId: String, category: String, from: Date, to: Date
    ) async throws -> (slots: [ExamSlot], raw: String) {
        var req = request(path: schedulePath, token: token)
        req.httpMethod = scheduleMethod
        let iso = ISO8601DateFormatter()
        iso.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        let body: [String: String] = [
            "category": category,
            "startDate": iso.string(from: from),
            "endDate": iso.string(from: to),
            "wordId": wordId,
        ]
        req.httpBody = try JSONSerialization.data(withJSONObject: body)

        let data = try await send(req)
        let raw = preview(data, limit: 5000)
        guard let r = try? JSONDecoder().decode(ScheduleResponse.self, from: data) else {
            throw InfoCarError.decoding(preview(data))
        }

        var slots: [ExamSlot] = []
        for day in r.schedule?.scheduledDays ?? [] {
            for hour in day.scheduledHours ?? [] {
                let fallback = [day.day, hour.time].compactMap { $0 }.joined(separator: "T")
                for (type, exams) in [(ExamType.practice, hour.practiceExams), (ExamType.theory, hour.theoryExams)] {
                    for exam in exams ?? [] {
                        let dateString = exam.date ?? fallback
                        guard let date = parseDate(dateString) else { continue }
                        slots.append(ExamSlot(
                            id: exam.id ?? "\(type.rawValue)-\(dateString)",
                            date: date,
                            places: exam.places ?? 1,
                            type: type
                        ))
                    }
                }
            }
        }
        return (slots, raw)
    }

    // MARK: Pomocnicze

    private static func request(path: String, token: String) -> URLRequest {
        var req = URLRequest(url: baseURL.appendingPathComponent(path))
        req.timeoutInterval = 20
        req.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.setValue("application/json", forHTTPHeaderField: "Accept")
        return req
    }

    private static func send(_ req: URLRequest) async throws -> Data {
        let (data, resp) = try await URLSession.shared.data(for: req)
        guard let http = resp as? HTTPURLResponse else { throw InfoCarError.http(-1, "") }
        if http.statusCode == 401 || http.statusCode == 403 { throw InfoCarError.unauthorized }
        guard (200..<300).contains(http.statusCode) else {
            throw InfoCarError.http(http.statusCode, preview(data))
        }
        return data
    }

    private static func preview(_ data: Data, limit: Int = 300) -> String {
        String(String(decoding: data, as: UTF8.self).prefix(limit))
    }

    static func parseDate(_ s: String) -> Date? {
        let iso = ISO8601DateFormatter()
        iso.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let d = iso.date(from: s) { return d }
        iso.formatOptions = [.withInternetDateTime]
        if let d = iso.date(from: s) { return d }

        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = TimeZone(identifier: "Europe/Warsaw")
        for format in ["yyyy-MM-dd'T'HH:mm:ss.SSS", "yyyy-MM-dd'T'HH:mm:ss", "yyyy-MM-dd'T'HH:mm", "yyyy-MM-dd HH:mm:ss"] {
            f.dateFormat = format
            if let d = f.date(from: s) { return d }
        }
        return nil
    }
}

enum InfoCarError: LocalizedError {
    case unauthorized
    case http(Int, String)
    case decoding(String)
    case missingSettings(String)

    var errorDescription: String? {
        switch self {
        case .unauthorized: return "Sesja info-car wygasła – zaloguj się ponownie."
        case let .http(code, body): return "Błąd serwera (\(code)). \(body)"
        case let .decoding(body): return "Nieznany format odpowiedzi – API mogło się zmienić. Początek: \(body)"
        case let .missingSettings(msg): return msg
        }
    }
}

// MARK: - Format odpowiedzi (wszystko opcjonalne, żeby drobne zmiany nie psuły aplikacji)

private struct WordCentersResponse: Decodable {
    let words: [WordCenter]?
}

private struct ScheduleResponse: Decodable {
    let schedule: Schedule?

    struct Schedule: Decodable { let scheduledDays: [Day]? }
    struct Day: Decodable { let day: String?; let scheduledHours: [Hour]? }
    struct Hour: Decodable { let time: String?; let theoryExams: [Exam]?; let practiceExams: [Exam]? }

    struct Exam: Decodable {
        let id: String?
        let places: Int?
        let date: String?

        private enum CodingKeys: String, CodingKey { case id, places, date }

        init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            if let s = try? c.decode(String.self, forKey: .id) {
                id = s
            } else if let i = try? c.decode(Int.self, forKey: .id) {
                id = String(i)
            } else {
                id = nil
            }
            places = try? c.decode(Int.self, forKey: .places)
            date = try? c.decode(String.self, forKey: .date)
        }
    }
}
