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

    var body: some View {
        ZStack {
            Color(red: 0.05, green: 0.14, blue: 0.20).ignoresSafeArea()
            if let port = server.port {
                FlightWebView(port: port)
                    .ignoresSafeArea()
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
    }
}

struct FlightWebView: UIViewRepresentable {
    let port: UInt16

    func makeUIView(context: Context) -> WKWebView {
        let config = WKWebViewConfiguration()
        config.allowsInlineMediaPlayback = true
        config.defaultWebpagePreferences.allowsContentJavaScript = true
        // A real app viewport: keep the site's CSS pixels 1:1 with the
        // device and prevent Safari-style pinch/double-tap page magnification.
        // This does not alter the game's own 3D camera or render scaling.
        let fixedViewport = #"""
        (() => {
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
                panel.textContent = 'READY ' + document.readyState + '\n' +
                  'FRAME ' + typeof frame + '\n' +
                  'HUD ' + (document.getElementById('gsVal')?.textContent ?? '?') + '\n' +
                  'MOBILE ' + !!document.getElementById('iphoneFlightControls') + '\n' +
                  'VIEW ' + innerWidth + '×' + innerHeight + ' @' + devicePixelRatio + '\n' +
                  'ZOOM ' + (window.visualViewport?.scale ?? '?') + '\n' +
                  failures.slice(0, 3).join('\n');
              };
              document.addEventListener('DOMContentLoaded', show);
              setInterval(show, 1500);
              // Exercise the actual renderer during CI, not only the menu.
              const startFlight = () => {
                const start = document.getElementById('menuSingle');
                if (start) start.click();
                else setTimeout(startFlight, 500);
              };
              window.addEventListener('load', () => setTimeout(startFlight, 1500));
            })();
            """#
            config.userContentController.addUserScript(WKUserScript(source: diagnostics,
                injectionTime: .atDocumentStart, forMainFrameOnly: true))
        }
        if let scriptURL = Bundle.main.url(forResource: "mobile-controls", withExtension: "js"),
           let source = try? String(contentsOf: scriptURL, encoding: .utf8) {
            config.userContentController.addUserScript(WKUserScript(source: source,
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
        view.load(URLRequest(url: URL(string: "http://127.0.0.1:\(port)/index.html")!))
        return view
    }

    func updateUIView(_ uiView: WKWebView, context: Context) {}
    func makeCoordinator() -> Coordinator { Coordinator() }

    final class Coordinator: NSObject, WKNavigationDelegate {
        func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
            if ProcessInfo.processInfo.arguments.contains("--smoke-web") {
                webView.evaluateJavaScript("document.readyState + ' game=' + typeof frame") { result, error in
                    NSLog("ISLEFLIGHT WEB READY %@ %@", String(describing: result), String(describing: error))
                }
            }
        }

        func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!,
                     withError error: Error) {
            NSLog("ISLEFLIGHT WEB FAILED %@", error.localizedDescription)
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
