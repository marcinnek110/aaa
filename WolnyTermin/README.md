# Wolny Termin – prywatny „łowca” terminów egzaminu na prawo jazdy (iOS)

Aplikacja do **własnego użytku**, instalowana z Xcode na swoim iPhonie.
Co robi:

- Logujesz się do info-car.pl w okienku wewnątrz aplikacji. Aplikacja przechwytuje token sesji, a hasło nie trafia do niej.
- Wybierasz ośrodek WORD, kategorię, rodzaj egzaminu (teoria lub praktyka) i datę „najpóźniej do”.
- Aplikacja co X sekund (domyślnie 60) sprawdza harmonogram. Gdy pojawi się nowy wolny termin, wysyła **powiadomienie z dźwiękiem**.
- Rezerwację robisz sam w info-car, z linku w aplikacji.

## Wymagania

- Mac z Xcode 15 lub nowszym
- iPhone z iOS 17 lub nowszym i kabel USB
- Wystarczy darmowe Apple ID. Przy darmowym koncie aplikacja działa **7 dni**, potem trzeba ją ponownie uruchomić z Xcode.

## Instalacja krok po kroku

1. **Xcode → File → New → Project → iOS → App**
   - Product Name: `WolnyTermin`
   - Interface: **SwiftUI**, Language: **Swift**, Storage: None
2. Usuń z projektu wygenerowane pliki `ContentView.swift` i `WolnyTerminApp.swift`.
3. Przeciągnij do projektu w Xcode wszystkie pliki `.swift` z folderu `WolnyTermin/WolnyTermin/` w tym repo i zaznacz „Copy items if needed”.
4. Kliknij projekt, wybierz target **WolnyTermin**, a potem:
   - **General → Minimum Deployments:** iOS 17.0
   - **Signing & Capabilities:** Team = Twoje Apple ID (Personal Team). Jeśli Xcode zgłasza konflikt Bundle Identifier, zmień go na unikalny, np. `pl.twojeimie.wolnytermin`.
   - **+ Capability → Background Modes →** zaznacz **Background fetch**.
   - **Info:** dodaj klucz `Permitted background task scheduler identifiers` (tablica) z jedną pozycją `pl.wolnytermin.refresh`.
5. Na iPhonie włącz **Ustawienia → Prywatność i ochrona → Tryb dewelopera** (pojawia się po pierwszym podłączeniu do Xcode) i zrestartuj telefon.
6. Wybierz iPhone'a jako urządzenie docelowe w Xcode i kliknij ▶︎ Run.
7. Za pierwszym razem: **Ustawienia → Ogólne → VPN i urządzenia → [Twoje Apple ID] → Ufaj**.

## Użytkowanie

1. **Zaloguj w info-car.** Zaloguj się i wejdź w zapisy na egzamin. Okno zamknie się samo, gdy złapie token.
2. **Pobierz listę ośrodków** i wybierz swój WORD.
3. Ustaw kategorię, rodzaj i datę, potem **Start**.
4. Zostaw telefon z otwartą aplikacją na ładowarce. Opcja „Nie wygaszaj ekranu” jest domyślnie włączona.

## Ograniczenia, o których warto wiedzieć

- **Tło.** iOS nie pozwala aplikacjom odpytywać serwera co minutę w tle. Opcja „w tle” to tylko dodatek, bo system uruchamia ją, kiedy chce, zwykle co kilkanaście minut lub rzadziej. Pewne sprawdzanie działa tylko przy **otwartej aplikacji**.
- **Wygasanie tokenu.** Gdy token wygaśnie, dostaniesz powiadomienie i trzeba zalogować się ponownie. Zwykle wystarczy jedno kliknięcie, bo ciasteczka są zapamiętane.
- **Nieoficjalne API.** info-car nie ma publicznego API. Adresy są zebrane w `InfoCarClient.swift` i mogą się zmienić. Wtedy:
  1. Na komputerze zaloguj się na info-car.pl i otwórz Narzędzia deweloperskie (F12) → **Sieć / Network**.
  2. Wejdź w wybór terminu egzaminu i znajdź zapytanie z harmonogramem.
  3. Porównaj adres, metodę (GET/PUT/POST) i treść z `schedulePath`, `scheduleMethod` i polami `body`.
  4. Odpowiedź z serwera zobaczysz też w aplikacji, w sekcji **Diagnostyka**.
- **Bądź grzeczny dla serwera.** Minimalny odstęp to 30 s. Częstsze odpytywanie może skończyć się blokadą konta. Sprawdź też regulamin info-car.

## Pliki

| Plik | Zawartość |
|---|---|
| `WolnyTerminApp.swift` | Punkt startowy, zadanie w tle, powiadomienia przy otwartej aplikacji |
| `ContentView.swift` | Cały interfejs (formularz) |
| `LoginView.swift` | Logowanie w WebView i przechwycenie tokenu |
| `InfoCarClient.swift` | Zapytania do info-car i parsowanie odpowiedzi |
| `Monitor.swift` | Pętla sprawdzania, wykrywanie nowych terminów, powiadomienia, tło |
| `TokenStore.swift` | Zapis tokenu w Keychain |
| `Models.swift` | Modele danych i ustawienia |
