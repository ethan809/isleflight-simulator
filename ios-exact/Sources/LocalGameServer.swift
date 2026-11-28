import Foundation
import Network

/// The game's GLB models are loaded using fetch(). A loopback HTTP origin is
/// needed on iOS: file:// fetch is restricted by WebKit, while the website's
/// relative URLs work normally when served from this bundled localhost site.
final class LocalGameServer: ObservableObject {
    @Published private(set) var port: UInt16?
    @Published private(set) var error: String?

    private let queue = DispatchQueue(label: "isleflight.offline.site", qos: .userInitiated)
    private var listener: NWListener?

    func start() {
        guard listener == nil else { return }
        guard Bundle.main.url(forResource: "index", withExtension: "html", subdirectory: "Game") != nil else {
            error = "The original website files are missing from this build."
            return
        }
        do {
            let parameters = NWParameters.tcp
            parameters.requiredLocalEndpoint = .hostPort(host: "127.0.0.1", port: .any)
            let listener = try NWListener(using: parameters, on: .any)
            self.listener = listener
            listener.newConnectionHandler = { [weak self] connection in
                guard let self else { connection.cancel(); return }
                connection.start(queue: self.queue)
                self.receiveRequest(connection)
            }
            listener.stateUpdateHandler = { [weak self, weak listener] state in
                switch state {
                case .ready:
                    let boundPort = listener?.port?.rawValue
                    DispatchQueue.main.async { self?.port = boundPort }
                case .failed(let reason):
                    DispatchQueue.main.async { self?.error = "Could not launch the game: \(reason)" }
                default: break
                }
            }
            listener.start(queue: queue)
        } catch {
            self.error = "Could not start the offline game: \(error.localizedDescription)"
        }
    }

    private func receiveRequest(_ connection: NWConnection) {
        connection.receive(minimumIncompleteLength: 1, maximumLength: 32 * 1024) { [weak self] data, _, _, failure in
            guard let self, failure == nil, let data,
                  let request = String(data: data, encoding: .utf8),
                  let firstLine = request.components(separatedBy: "\r\n").first else {
                connection.cancel()
                return
            }
            let fields = firstLine.split(separator: " ")
            guard fields.count >= 2, fields[0] == "GET" else {
                self.respond(connection, status: "405 Method Not Allowed", body: Data())
                return
            }
            let requested = String(fields[1].split(separator: "?", maxSplits: 1).first ?? "")
            let path = (requested.removingPercentEncoding ?? requested)
            let relative = path == "/" ? "index.html" : String(path.dropFirst())
            // Only known public game files are exposed; no arbitrary Bundle
            // paths or parent traversal can be read via a crafted URL.
            guard (relative == "index.html" || relative.hasPrefix("assets/")),
                  !relative.contains(".."), !relative.contains("\\"),
                  !relative.contains("//"), !relative.hasSuffix("/") else {
                self.respond(connection, status: "404 Not Found", body: Data())
                return
            }
            guard let root = Bundle.main.resourceURL?.appendingPathComponent("Game", isDirectory: true),
                  let fileData = try? Data(contentsOf: root.appendingPathComponent(relative), options: .mappedIfSafe) else {
                self.respond(connection, status: "404 Not Found", body: Data())
                return
            }
            let mime: String
            switch URL(fileURLWithPath: relative).pathExtension.lowercased() {
            case "html": mime = "text/html; charset=utf-8"
            case "js": mime = "text/javascript; charset=utf-8"
            case "json": mime = "application/json"
            case "glb": mime = "model/gltf-binary"
            case "png": mime = "image/png"
            case "webp": mime = "image/webp"
            case "svg": mime = "image/svg+xml"
            case "txt": mime = "text/plain; charset=utf-8"
            default: mime = "application/octet-stream"
            }
            self.respond(connection, status: "200 OK", body: fileData, mime: mime)
        }
    }

    private func respond(_ connection: NWConnection, status: String, body: Data,
                         mime: String = "text/plain; charset=utf-8") {
        let headers = "HTTP/1.1 \(status)\r\nContent-Type: \(mime)\r\nContent-Length: \(body.count)\r\nCache-Control: no-store\r\nConnection: close\r\nX-Content-Type-Options: nosniff\r\n\r\n"
        var message = Data(headers.utf8)
        message.append(body)
        // index.html is several megabytes of JavaScript. Closing a socket
        // immediately after a single huge send can truncate the response on
        // a physical device, even when the simulator's loopback is fast.
        // Stream bounded chunks, then gracefully finish the TCP write side.
        func sendChunk(from offset: Int) {
            guard offset < message.count else {
                connection.send(content: nil, contentContext: .defaultMessage,
                                isComplete: true, completion: .contentProcessed { _ in
                    connection.cancel()
                })
                return
            }
            let end = min(offset + 64 * 1024, message.count)
            connection.send(content: message.subdata(in: offset..<end),
                            completion: .contentProcessed { error in
                guard error == nil else { connection.cancel(); return }
                sendChunk(from: end)
            })
        }
        sendChunk(from: 0)
    }

    deinit { listener?.cancel() }
}
