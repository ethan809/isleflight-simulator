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
        if let scriptURL = Bundle.main.url(forResource: "mobile-controls", withExtension: "js"),
           let source = try? String(contentsOf: scriptURL, encoding: .utf8) {
            config.userContentController.addUserScript(WKUserScript(source: source,
                injectionTime: .atDocumentEnd, forMainFrameOnly: true))
        }
        let view = WKWebView(frame: .zero, configuration: config)
        view.navigationDelegate = context.coordinator
        view.isOpaque = false
        view.backgroundColor = UIColor(red: 0.14, green: 0.28, blue: 0.34, alpha: 1)
        view.scrollView.isScrollEnabled = false
        view.scrollView.bounces = false
        view.scrollView.contentInsetAdjustmentBehavior = .never
        view.allowsBackForwardNavigationGestures = false
        if #available(iOS 16.4, *) { view.isInspectable = true }
        view.load(URLRequest(url: URL(string: "http://127.0.0.1:\(port)/index.html")!))
        return view
    }

    func updateUIView(_ uiView: WKWebView, context: Context) {}
    func makeCoordinator() -> Coordinator { Coordinator() }

    final class Coordinator: NSObject, WKNavigationDelegate {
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
