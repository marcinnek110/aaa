import SwiftUI

struct ContentView: View {
    @EnvironmentObject private var settings: AppSettings
    @EnvironmentObject private var monitor: MonitorService
    @Environment(\.scenePhase) private var scenePhase

    @State private var token: String? = TokenStore.load()
    @State private var showLogin = false
    @State private var showPaste = false
    @State private var pastedToken = ""

    @State private var centers: [WordCenter] = []
    @State private var centersError: String?
    @State private var loadingCenters = false
    @State private var centerQuery = ""

    private var canCheck: Bool { token != nil && !settings.wordId.isEmpty }

    var body: some View {
        NavigationStack {
            Form {
                accountSection
                centerSection
                examSection
                monitorSection
                resultsSection
                debugSection
            }
            .navigationTitle("Wolny Termin")
            .sheet(isPresented: $showLogin) {
                LoginSheet { newToken in
                    TokenStore.save(newToken)
                    token = newToken
                    showLogin = false
                }
            }
            .alert("Wklej token", isPresented: $showPaste) {
                TextField("eyJ…", text: $pastedToken)
                Button("Zapisz") {
                    let t = pastedToken
                        .replacingOccurrences(of: "Bearer ", with: "")
                        .trimmingCharacters(in: .whitespacesAndNewlines)
                    guard !t.isEmpty else { return }
                    TokenStore.save(t)
                    token = t
                }
                Button("Anuluj", role: .cancel) {}
            } message: {
                Text("Token z nagłówka Authorization (Narzędzia deweloperskie → Sieć).")
            }
            .task { await Notifier.requestPermission() }
            .onChange(of: scenePhase) { _, phase in
                if phase == .background { BackgroundRefresh.schedule() }
            }
            .onChange(of: settings.keepScreenOn) { _, on in
                if monitor.isRunning { UIApplication.shared.isIdleTimerDisabled = on }
            }
        }
    }

    // MARK: Sekcje

    private var accountSection: some View {
        Section("Konto info-car") {
            if let token {
                if let exp = TokenStore.expiry(of: token) {
                    LabeledContent("Token ważny do", value: exp.formatted(date: .abbreviated, time: .shortened))
                    if exp < Date() {
                        Text("Token wygasł – zaloguj się ponownie.").foregroundStyle(.red)
                    }
                } else {
                    Label("Zalogowano", systemImage: "checkmark.circle")
                }
            } else {
                Text("Nie zalogowano").foregroundStyle(.secondary)
            }
            Button(token == nil ? "Zaloguj w info-car" : "Zaloguj ponownie") { showLogin = true }
            Button("Wklej token ręcznie") {
                pastedToken = ""
                showPaste = true
            }
            if token != nil {
                Button("Wyloguj", role: .destructive) {
                    TokenStore.delete()
                    token = nil
                    monitor.stop()
                }
            }
        }
    }

    private var filteredCenters: [WordCenter] {
        let q = centerQuery.trimmingCharacters(in: .whitespaces)
        guard !q.isEmpty else { return centers }
        return centers.filter { $0.name.localizedCaseInsensitiveContains(q) }
    }

    private var centerSection: some View {
        Section("Ośrodek WORD") {
            if !settings.wordId.isEmpty {
                LabeledContent("Wybrany", value: settings.wordName.isEmpty ? "ID \(settings.wordId)" : settings.wordName)
            }
            Button(loadingCenters ? "Pobieranie…" : "Pobierz listę ośrodków") {
                Task { await loadCenters() }
            }
            .disabled(token == nil || loadingCenters)

            if let centersError {
                Text(centersError).font(.footnote).foregroundStyle(.red)
            }
            if !centers.isEmpty {
                TextField("Szukaj, np. Warszawa", text: $centerQuery)
                ForEach(filteredCenters.prefix(30)) { center in
                    Button {
                        settings.wordId = center.id
                        settings.wordName = center.name
                    } label: {
                        HStack {
                            Text(center.name).foregroundStyle(.primary)
                            Spacer()
                            if center.id == settings.wordId { Image(systemName: "checkmark") }
                        }
                    }
                }
            }
            TextField("ID ośrodka (ręcznie)", text: $settings.wordId)
                .keyboardType(.numberPad)
                .onChange(of: settings.wordId) { _, newId in
                    if !centers.contains(where: { $0.id == newId }) { settings.wordName = "" }
                }
        }
    }

    private var examSection: some View {
        Section("Egzamin") {
            Picker("Kategoria", selection: $settings.category) {
                ForEach(AppSettings.categories, id: \.self) { Text($0) }
            }
            Picker("Rodzaj", selection: $settings.examType) {
                ForEach(ExamType.allCases) { Text($0.label).tag($0) }
            }
            .pickerStyle(.segmented)
            DatePicker("Najpóźniej do", selection: $settings.deadline, in: Date()..., displayedComponents: .date)
        }
    }

    private var monitorSection: some View {
        Section {
            Stepper("Sprawdzaj co \(settings.interval) s", value: $settings.interval, in: 30...600, step: 15)
            Toggle("Nie wygaszaj ekranu", isOn: $settings.keepScreenOn)
            Toggle("Sprawdzaj też w tle (rzadko)", isOn: $settings.backgroundEnabled)

            if monitor.isRunning {
                Button("Zatrzymaj", role: .destructive) { monitor.stop() }
            } else {
                Button("Start") { monitor.start(settings: settings) }
                    .disabled(!canCheck)
            }
            Button(monitor.isChecking ? "Sprawdzam…" : "Sprawdź teraz") {
                Task { await monitor.checkNow(settings: settings) }
            }
            .disabled(monitor.isChecking || !canCheck)

            if let last = monitor.lastCheck {
                LabeledContent("Ostatnie sprawdzenie", value: last.formatted(date: .omitted, time: .standard))
            }
            if let err = monitor.lastError {
                Text(err).font(.footnote).foregroundStyle(.red)
            }
        } header: {
            Text("Monitorowanie")
        } footer: {
            Text("iOS nie pozwala aplikacjom sprawdzać co minutę w tle. Najpewniej działa przy otwartej aplikacji i telefonie na ładowarce.")
        }
    }

    private var resultsSection: some View {
        Section("Pasujące wolne terminy (\(monitor.slots.count))") {
            if monitor.slots.isEmpty {
                Text(monitor.lastCheck == nil ? "Jeszcze nie sprawdzano." : "Brak wolnych terminów.")
                    .foregroundStyle(.secondary)
            }
            ForEach(monitor.slots) { slot in
                VStack(alignment: .leading, spacing: 2) {
                    Text(Formatters.slot(slot.date))
                    Text("Wolnych miejsc: \(slot.places)").font(.caption).foregroundStyle(.secondary)
                }
            }
            Link("Otwórz info-car, żeby zarezerwować", destination: InfoCarClient.bookingPage)
        }
    }

    private var debugSection: some View {
        Section("Diagnostyka") {
            DisclosureGroup("Ostatnia odpowiedź serwera") {
                Text(monitor.raw.isEmpty ? "—" : monitor.raw)
                    .font(.caption.monospaced())
                    .textSelection(.enabled)
            }
            Button("Wyczyść pamięć powiadomień") { Checker.resetMemory() }
        }
    }

    // MARK: Akcje

    private func loadCenters() async {
        guard let token else { return }
        loadingCenters = true
        defer { loadingCenters = false }
        do {
            centers = try await InfoCarClient.wordCenters(token: token)
            centersError = centers.isEmpty ? "Lista jest pusta." : nil
        } catch {
            centersError = error.localizedDescription
        }
    }
}
