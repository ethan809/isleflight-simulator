import SwiftUI
import WebKit
import UIKit

@main
struct IsleflightExactApp: App {
    var body: some Scene {
        WindowGroup {
            ExactFlightView()
                .statusBarHidden()
                .persistentSystemOverlays(.hidden)
        }
    }
}

/// Unlike the separate SceneKit prototype, this is the actual browser game:
/// the very same HTML, JavaScript, 3D assets, maps and flight-model equations.
/// They are bundled inside the IPA and served over loopback so fetch(GLB)
/// behaves exactly as on the website, including with no internet connection.
struct ExactFlightView: View {
    @StateObject private var server = LocalGameServer()
    @State private var gameReady = false
    @State private var loadingSlowly = false
    @State private var loadingError: String?
    @State private var retryNumber = 0
    @State private var safeMode = UserDefaults.standard.bool(forKey: "isleflightSafeMode")

    var body: some View {
        ZStack {
            Color(red: 0.05, green: 0.14, blue: 0.20).ignoresSafeArea()
            if let port = server.port {
                FlightWebView(port: port, gameReady: $gameReady, loadingError: $loadingError,
                              safeMode: $safeMode, retryNumber: $retryNumber)
                    .id(retryNumber)
                    .ignoresSafeArea()
                if !gameReady {
                    Color(red: 0.05, green: 0.14, blue: 0.20).ignoresSafeArea()
                    VStack(spacing: 14) {
                        Image(systemName: "airplane")
                            .font(.system(size: 42, weight: .medium))
                            .foregroundStyle(.cyan)
                        Text("ISLEFLIGHT")
                            .font(.system(size: 28, weight: .bold, design: .rounded))
                        if safeMode {
                            Text("Reduced-memory scenery enabled")
                                .font(.footnote)
                                .foregroundStyle(.cyan)
                        }
                        if let loadingError {
                            Text(loadingError)
                                .font(.footnote)
                                .multilineTextAlignment(.center)
                        } else {
                            ProgressView("Opening original flight simulator…")
                                .tint(.cyan)
                        }
                        if loadingSlowly && loadingError == nil {
                            Text("Still loading the aircraft and scenery. You can retry if it stays here.")
                                .font(.footnote)
                                .multilineTextAlignment(.center)
                        }
                        if loadingSlowly || loadingError != nil {
                            Button("Reload game") {
                                gameReady = false
                                loadingSlowly = false
                                if loadingError != nil { safeMode = true }
                                loadingError = nil
                                retryNumber += 1
                            }
                            .buttonStyle(.borderedProminent)
                            .tint(.cyan)
                        }
                    }
                    .foregroundStyle(.white)
                    .padding(24)
                    .frame(maxWidth: 380)
                }
            } else {
                VStack(spacing: 14) {
                    Image(systemName: "airplane")
                        .font(.system(size: 42, weight: .medium))
                    Text("ISLEFLIGHT")
                        .font(.system(size: 26, weight: .bold, design: .rounded))
                    if let error = server.error {
                        Text(error)
                            .font(.footnote)
                            .multilineTextAlignment(.center)
                    } else {
                        ProgressView("Loading original simulator…")
                            .tint(.cyan)
                    }
                }
                .foregroundStyle(.white)
            }
        }
        .onAppear { server.start() }
        .onChange(of: server.port) { _, port in
            if port != nil { warnIfSlow(retryNumber) }
        }
        .onChange(of: retryNumber) { _, attempt in
            loadingSlowly = false
            warnIfSlow(attempt)
        }
    }

    private func warnIfSlow(_ attempt: Int) {
        DispatchQueue.main.asyncAfter(deadline: .now() + 20) {
            if retryNumber == attempt && !gameReady { loadingSlowly = true }
        }
    }
}

struct FlightWebView: UIViewRepresentable {
    let port: UInt16
    @Binding var gameReady: Bool
    @Binding var loadingError: String?
    @Binding var safeMode: Bool
    @Binding var retryNumber: Int

    func makeUIView(context: Context) -> WKWebView {
        let config = WKWebViewConfiguration()
        config.allowsInlineMediaPlayback = true
        config.defaultWebpagePreferences.allowsContentJavaScript = true
        // A real app viewport: keep the site's CSS pixels 1:1 with the
        // device and prevent Safari-style pinch/double-tap page magnification.
        // This does not alter the game's own 3D camera or render scaling.
        let fixedViewport = #"""
        (() => {
          window.isleflightIOSApp = true;
          // Start iPhone 15-class devices at balanced quality. Preserve an
          // explicit quality choice, but migrate the old automatic Low default.
          try {
            const chosen = localStorage.getItem('isleflight-quality-user-choice') === '1';
            const previous = localStorage.getItem('isleflight-graphics');
            if (!chosen && (!previous || previous === 'low')) {
              localStorage.setItem('isleflight-graphics', 'medium');
            }
          } catch (_) {}
          const lockViewport = () => {
            let viewport = document.querySelector('meta[name="viewport"]');
            if (!viewport) {
              viewport = document.createElement('meta');
              viewport.name = 'viewport';
              document.head.appendChild(viewport);
            }
            viewport.content = 'width=device-width, initial-scale=1, minimum-scale=1, maximum-scale=1, user-scalable=no, viewport-fit=cover';
            document.documentElement.style.webkitTextSizeAdjust = '100%';
          };
          if (document.readyState === 'loading') {
            document.addEventListener('DOMContentLoaded', lockViewport, { once: true });
          } else {
            lockViewport();
          }
        })();
        """#
        config.userContentController.addUserScript(WKUserScript(source: fixedViewport,
            injectionTime: .atDocumentStart, forMainFrameOnly: true))
        // Signal as soon as the actual game menu exists. Do not wait for all
        // WebGL assets and third-party resources to finish loading.
        let menuReady = #"""
        (() => {
          let sent = false;
          const notify = () => {
            if (sent || !document.getElementById('mainMenu')) return;
            sent = true;
            observer.disconnect();
            window.webkit?.messageHandlers?.isleflightReady?.postMessage('ready');
          };
          const observer = new MutationObserver(notify);
          observer.observe(document, { subtree: true, childList: true });
          window.addEventListener('load', notify, { once: true });
          notify();
        })();
        """#
        config.userContentController.add(context.coordinator, name: "isleflightReady")
        config.userContentController.addUserScript(WKUserScript(source: menuReady,
            injectionTime: .atDocumentStart, forMainFrameOnly: true))
        // Both editions use this one shared controls file. Inject it early
        // into the offline app; the website loads it from the main menu.
        if let scriptURL = Bundle.main.url(forResource: "mobile-controls", withExtension: "js",
                                           subdirectory: "Game/assets"),
           let source = try? String(contentsOf: scriptURL, encoding: .utf8) {
            config.userContentController.addUserScript(WKUserScript(source: source,
                injectionTime: .atDocumentStart, forMainFrameOnly: true))
        }
        if ProcessInfo.processInfo.arguments.contains("--smoke-web") {
            let diagnostics = #"""
            (() => {
              const failures = [];
              window.addEventListener('error', event => failures.push(
                String(event.message) + ' ' + String(event.filename) + ':' + String(event.lineno)));
              window.addEventListener('unhandledrejection', event => failures.push(
                'PROMISE ' + String(event.reason)));
              const show = () => {
                if (!document.body) return;
                let panel = document.getElementById('iphoneDiagnostics');
                if (!panel) {
                  panel = document.createElement('pre'); panel.id = 'iphoneDiagnostics';
                  panel.style.cssText = 'position:fixed;z-index:999999;left:8px;top:8px;' +
                    'max-width:92vw;white-space:pre-wrap;font:11px monospace;color:#fff;' +
                    'background:#0c1829ed;padding:8px;pointer-events:none';
                  document.body.appendChild(panel);
                }
                const help = document.querySelector('footer .controls');
                const touch = document.getElementById('iphoneFlightControls');
                panel.textContent = 'READY ' + document.readyState + '\n' +
                  'FRAME ' + typeof frame + '\n' +
                  'AIRCRAFT ' + (document.getElementById('typeBadge')?.textContent ?? '?') + '\n' +
                  'PC HELP ' + (help && getComputedStyle(help).display === 'none' ? 'HIDDEN' : 'VISIBLE') + '\n' +
                  'TOUCH ' + (touch && !touch.classList.contains('isCollapsed') ? 'SHOWN' : 'HIDDEN') + '\n' +
                  'HUD ' + (document.getElementById('gsVal')?.textContent ?? '?') + '\n' +
                  'VIEW ' + innerWidth + '×' + innerHeight + ' @' + devicePixelRatio + '\n' +
                  'ZOOM ' + (window.visualViewport?.scale ?? '?') + '\n' +
                  failures.slice(0, 3).join('\n');
              };
              document.addEventListener('DOMContentLoaded', show);
              setInterval(show, 1500);

              // Exercise the same quick-change aircraft selector used in flight.
              // This catches cases where a new aircraft silently keeps the generic fallback.
              const startFlight = () => {
                const start = document.getElementById('menuSingle');
                if (!start) { setTimeout(startFlight, 500); return; }
                start.click();
                setTimeout(() => {
                  const mobile = document.getElementById('menuMobileMode');
                  if (mobile) {
                    mobile.checked = true;
                    mobile.dispatchEvent(new Event('change', { bubbles: true }));
                  }
                  const openAircraft = () => {
                    const button = document.getElementById('quickSwapBtn');
                    const select = document.getElementById('quickFleet');
                    if (!button || !select) { setTimeout(openAircraft, 500); return; }
                    button.click();
                    select.value = 'Concorde';
                    select.dispatchEvent(new Event('change', { bubbles: true }));
                    document.getElementById('quickClose')?.click();
                    const waitForModel = () => {
                      const badge = document.getElementById('typeBadge')?.textContent || '';
                      if (badge.includes('CONCORDE') && badge.includes('REAL 3D MESH')) {
                        document.documentElement.dataset.smokeConcorde = 'ready';
                      } else if (!badge.includes('MODEL LOAD FAILED')) {
                        setTimeout(waitForModel, 500);
                      }
                    };
                    setTimeout(waitForModel, 500);
                  };
                  openAircraft();
                }, 2500);
              };
              window.addEventListener('load', () => setTimeout(startFlight, 1500));
            })();
            """#
            config.userContentController.addUserScript(WKUserScript(source: diagnostics,
                injectionTime: .atDocumentStart, forMainFrameOnly: true))
        }
        let view = WKWebView(frame: .zero, configuration: config)
        view.navigationDelegate = context.coordinator
        view.isOpaque = false
        view.backgroundColor = UIColor(red: 0.14, green: 0.28, blue: 0.34, alpha: 1)
        view.scrollView.isScrollEnabled = false
        view.scrollView.bounces = false
        view.scrollView.bouncesZoom = false
        view.scrollView.minimumZoomScale = 1
        view.scrollView.maximumZoomScale = 1
        view.scrollView.pinchGestureRecognizer?.isEnabled = false
        view.scrollView.contentInsetAdjustmentBehavior = .never
        view.allowsBackForwardNavigationGestures = false
        view.pageZoom = 1
        if #available(iOS 16.4, *) { view.isInspectable = true }
        let page = safeMode ? "index.html?safe=1" : "index.html"
        view.load(URLRequest(url: URL(string: "http://127.0.0.1:\(port)/\(page)")!))
        return view
    }

    func updateUIView(_ uiView: WKWebView, context: Context) {}
    func makeCoordinator() -> Coordinator { Coordinator(self) }

    final class Coordinator: NSObject, WKNavigationDelegate, WKScriptMessageHandler {
        var parent: FlightWebView

        init(_ parent: FlightWebView) { self.parent = parent }

        func userContentController(_ userContentController: WKUserContentController,
                                   didReceive message: WKScriptMessage) {
            guard message.name == "isleflightReady" else { return }
            DispatchQueue.main.async {
                self.parent.gameReady = true
                self.parent.loadingError = nil
            }
        }

        func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
            webView.evaluateJavaScript("!!document.getElementById('mainMenu')") { result, _ in
                if result as? Bool == true {
                    DispatchQueue.main.async { self.parent.gameReady = true }
                }
            }
            if ProcessInfo.processInfo.arguments.contains("--smoke-web") {
                webView.evaluateJavaScript("document.readyState + ' game=' + typeof frame") { result, error in
                    NSLog("ISLEFLIGHT WEB READY %@ %@", String(describing: result), String(describing: error))
                }
            }
        }

        func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!,
                     withError error: Error) {
            NSLog("ISLEFLIGHT WEB FAILED %@", error.localizedDescription)
            DispatchQueue.main.async { self.parent.loadingError = error.localizedDescription }
        }

        func webView(_ webView: WKWebView, didFail navigation: WKNavigation!,
                     withError error: Error) {
            NSLog("ISLEFLIGHT WEB NAVIGATION FAILED %@", error.localizedDescription)
            DispatchQueue.main.async { self.parent.loadingError = error.localizedDescription }
        }

        func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
            DispatchQueue.main.async {
                self.parent.gameReady = false
                if !self.parent.safeMode {
                    self.parent.safeMode = true
                    UserDefaults.standard.set(true, forKey: "isleflightSafeMode")
                    self.parent.loadingError = nil
                    self.parent.retryNumber += 1
                } else {
                    self.parent.loadingError = "The game renderer stopped again in reduced-memory mode."
                }
            }
        }

        func webView(_ webView: WKWebView, decidePolicyFor action: WKNavigationAction,
                     decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
            guard let url = action.request.url else { decisionHandler(.cancel); return }
            // Preserve the offline game origin and handle license links outside
            // the embedded game, rather than navigating away from simulation.
            if url.host == "127.0.0.1" {
                decisionHandler(.allow)
            } else {
                if action.navigationType == .linkActivated {
                    UIApplication.shared.open(url)
                }
                decisionHandler(.cancel)
            }
        }
    }
}
