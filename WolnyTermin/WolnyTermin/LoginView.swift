import SwiftUI
import WebKit

/// Okno logowania do info-car. Logujesz się normalnie na ich stronie,
/// a aplikacja przechwytuje token z nagłówka "Authorization", który strona
/// sama dołącza do swoich zapytań. Hasło nie trafia do aplikacji.
struct LoginSheet: View {
    let onToken: (String) -> Void
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            InfoCarWebView(onToken: onToken)
                .ignoresSafeArea(edges: .bottom)
                .safeAreaInset(edge: .top) {
                    Text("Zaloguj się, a potem wejdź w zapisy na egzamin. Okno zamknie się samo po przechwyceniu tokenu.")
                        .font(.footnote)
                        .padding(8)
                        .frame(maxWidth: .infinity)
                        .background(.thinMaterial)
                }
                .navigationTitle("Logowanie info-car")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Zamknij") { dismiss() }
                    }
                }
        }
    }
}

struct InfoCarWebView: UIViewRepresentable {
    let onToken: (String) -> Void

    func makeCoordinator() -> Coordinator { Coordinator(onToken: onToken) }

    func makeUIView(context: Context) -> WKWebView {
        let ucc = WKUserContentController()
        ucc.addUserScript(WKUserScript(source: Self.hookJS, injectionTime: .atDocumentStart, forMainFrameOnly: false))
        ucc.add(context.coordinator, name: "token")

        let config = WKWebViewConfiguration()
        config.userContentController = ucc
        config.websiteDataStore = .default() // zapamiętuje ciasteczka – kolejne logowanie bywa automatyczne

        let webView = WKWebView(frame: .zero, configuration: config)
        webView.load(URLRequest(url: InfoCarClient.loginPage))
        return webView
    }

    func updateUIView(_ uiView: WKWebView, context: Context) {}

    static func dismantleUIView(_ uiView: WKWebView, coordinator: Coordinator) {
        uiView.configuration.userContentController.removeScriptMessageHandler(forName: "token")
    }

    final class Coordinator: NSObject, WKScriptMessageHandler {
        private let onToken: (String) -> Void
        private var delivered = false

        init(onToken: @escaping (String) -> Void) { self.onToken = onToken }

        func userContentController(_ controller: WKUserContentController, didReceive message: WKScriptMessage) {
            guard !delivered, let token = message.body as? String, token.count > 20 else { return }
            delivered = true
            onToken(token)
        }
    }

    /// Podpina się pod fetch i XMLHttpRequest strony i odczytuje nagłówek Authorization.
    private static let hookJS = """
    (function () {
      function send(v) {
        try {
          if (v && /^Bearer\\s+/i.test(v)) {
            window.webkit.messageHandlers.token.postMessage(v.replace(/^Bearer\\s+/i, ''));
          }
        } catch (e) {}
      }
      function scan(h) {
        if (!h) return;
        if (typeof h.get === 'function') { send(h.get('Authorization')); return; }
        if (Array.isArray(h)) { h.forEach(function (p) { if (String(p[0]).toLowerCase() === 'authorization') send(p[1]); }); return; }
        for (var k in h) { if (k.toLowerCase() === 'authorization') send(h[k]); }
      }
      var origFetch = window.fetch;
      if (origFetch) {
        window.fetch = function (input, init) {
          try { scan(init && init.headers); scan(input && input.headers); } catch (e) {}
          return origFetch.apply(this, arguments);
        };
      }
      var origSet = XMLHttpRequest.prototype.setRequestHeader;
      XMLHttpRequest.prototype.setRequestHeader = function (k, v) {
        try { if (String(k).toLowerCase() === 'authorization') send(v); } catch (e) {}
        return origSet.apply(this, arguments);
      };
    })();
    """
}
