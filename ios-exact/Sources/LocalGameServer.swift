import Foundation
import Combine
import Darwin

/// Serves the bundled original website on 127.0.0.1. A small blocking TCP
/// server avoids WebKit's file:// fetch restrictions and the connection resets
/// encountered when streaming large HTML responses with NWConnection.
final class LocalGameServer: ObservableObject {
    @Published private(set) var port: UInt16?
    @Published private(set) var error: String?

    private let stablePort: UInt16 = 37377
    private let acceptQueue = DispatchQueue(label: "isleflight.http.accept", qos: .userInitiated)
    private let clientQueue = DispatchQueue(label: "isleflight.http.clients",
                                            qos: .userInitiated, attributes: .concurrent)
    private var listenSocket: Int32 = -1

    func start() {
        guard listenSocket < 0 else { return }
        guard Bundle.main.url(forResource: "index", withExtension: "html", subdirectory: "Game") != nil else {
            error = "The original website files are missing from this build."
            return
        }

        let server = Darwin.socket(AF_INET, SOCK_STREAM, 0)
        guard server >= 0 else {
            error = "Could not create the offline game server (socket error \(errno))."
            return
        }

        var reuse: Int32 = 1
        withUnsafePointer(to: &reuse) {
            _ = Darwin.setsockopt(server, SOL_SOCKET, SO_REUSEADDR, $0,
                                  socklen_t(MemoryLayout<Int32>.size))
        }

        var address = sockaddr_in()
        address.sin_len = UInt8(MemoryLayout<sockaddr_in>.size)
        address.sin_family = sa_family_t(AF_INET)
        address.sin_port = in_port_t(stablePort).bigEndian
        _ = "127.0.0.1".withCString {
            Darwin.inet_pton(AF_INET, $0, &address.sin_addr)
        }

        let bound = withUnsafePointer(to: &address) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                Darwin.bind(server, $0, socklen_t(MemoryLayout<sockaddr_in>.size))
            }
        }
        guard bound == 0 && Darwin.listen(server, 32) == 0 else {
            let code = errno
            _ = Darwin.close(server)
            error = "Could not start the offline game (socket error \(code))."
            return
        }

        listenSocket = server
        port = stablePort

        acceptQueue.async { [weak self] in
            while let self, self.listenSocket == server {
                let client = Darwin.accept(server, nil, nil)
                if client < 0 {
                    if errno == EINTR { continue }
                    break
                }
                self.clientQueue.async { [weak self] in
                    guard let self else {
                        _ = Darwin.close(client)
                        return
                    }
                    self.serve(client)
                }
            }
        }
    }

    private func serve(_ client: Int32) {
        defer { _ = Darwin.close(client) }

        var noSigPipe: Int32 = 1
        withUnsafePointer(to: &noSigPipe) {
            _ = Darwin.setsockopt(client, SOL_SOCKET, SO_NOSIGPIPE, $0,
                                  socklen_t(MemoryLayout<Int32>.size))
        }
        var receiveTimeout = timeval(tv_sec: 5, tv_usec: 0)
        withUnsafePointer(to: &receiveTimeout) {
            _ = Darwin.setsockopt(client, SOL_SOCKET, SO_RCVTIMEO, $0,
                                  socklen_t(MemoryLayout<timeval>.size))
        }
        var sendTimeout = timeval(tv_sec: 30, tv_usec: 0)
        withUnsafePointer(to: &sendTimeout) {
            _ = Darwin.setsockopt(client, SOL_SOCKET, SO_SNDTIMEO, $0,
                                  socklen_t(MemoryLayout<timeval>.size))
        }

        // Read until the entire HTTP request header has arrived. TCP can
        // divide WebKit's GET request across several different recv calls.
        var requestBytes = Data()
        var input = [UInt8](repeating: 0, count: 8192)
        let headerTerminator = Data("\r\n\r\n".utf8)
        while requestBytes.range(of: headerTerminator) == nil {
            let count = input.withUnsafeMutableBytes {
                Darwin.recv(client, $0.baseAddress, $0.count, 0)
            }
            guard count > 0 else { return }
            requestBytes.append(contentsOf: input.prefix(count))
            if requestBytes.count > 32 * 1024 {
                respond(client, status: "431 Request Header Fields Too Large", body: Data())
                return
            }
        }

        guard let request = String(data: requestBytes, encoding: .utf8),
              let firstLine = request.components(separatedBy: "\r\n").first else {
            respond(client, status: "400 Bad Request", body: Data())
            return
        }
        let fields = firstLine.split(separator: " ")
        guard fields.count >= 2 && fields[0] == "GET" else {
            respond(client, status: "405 Method Not Allowed", body: Data())
            return
        }

        let rawPath = String(fields[1])
        let requested = String(rawPath.split(separator: "?", maxSplits: 1).first ?? "")
        let path = requested.removingPercentEncoding ?? requested
        let relative = path == "/" ? "index.html" : String(path.dropFirst())
        guard (relative == "index.html" || relative.hasPrefix("assets/")),
              !relative.contains(".."), !relative.contains("\\"),
              !relative.contains("//"), !relative.hasSuffix("/") else {
            respond(client, status: "404 Not Found", body: Data())
            return
        }

        guard let root = Bundle.main.resourceURL?.appendingPathComponent("Game", isDirectory: true),
              var fileData = try? Data(contentsOf: root.appendingPathComponent(relative), options: .mappedIfSafe) else {
            respond(client, status: "404 Not Found", body: Data())
            return
        }
        if relative == "index.html" && rawPath.contains("safe=1"),
           let page = String(data: fileData, encoding: .utf8) {
            let safer = page.replacingOccurrences(of: "nearWick?2:6", with: "nearWick?5:12")
                .replacingOccurrences(of: "iosBuildingIndex%8!==0", with: "iosBuildingIndex%15!==0")
            fileData = Data(safer.utf8)
        }

        if relative == "index.html" && ProcessInfo.processInfo.arguments.contains("--smoke-web") {
            NSLog("ISLEFLIGHT HTTP serving page: %d bytes", fileData.count)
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
        respond(client, status: "200 OK", body: fileData, mime: mime)
    }

    private func respond(_ client: Int32, status: String, body: Data,
                         mime: String = "text/plain; charset=utf-8") {
        let headers = "HTTP/1.0 \(status)\r\nContent-Type: \(mime)\r\nContent-Length: \(body.count)\r\nCache-Control: no-store\r\nConnection: close\r\nX-Content-Type-Options: nosniff\r\n\r\n"
        let headerSent = sendAll(Data(headers.utf8), to: client)
        let bodySent = headerSent && sendAll(body, to: client)
        // Every byte has been written before the TCP FIN; no NWConnection
        // cancellation can truncate the flight simulator's large HTML page.
        _ = Darwin.shutdown(client, Int32(SHUT_WR))
        if body.count > 1024 * 1024 && ProcessInfo.processInfo.arguments.contains("--smoke-web") {
            NSLog("ISLEFLIGHT HTTP response completed: %d bytes, success=%d",
                  body.count, bodySent ? 1 : 0)
        }
    }

    private func sendAll(_ data: Data, to client: Int32) -> Bool {
        data.withUnsafeBytes { bytes in
            guard let base = bytes.baseAddress else { return true }
            var offset = 0
            while offset < bytes.count {
                let sent = Darwin.send(client, base.advanced(by: offset),
                                       bytes.count - offset, 0)
                if sent > 0 {
                    offset += sent
                } else if sent < 0 && errno == EINTR {
                    continue
                } else {
                    return false
                }
            }
            return true
        }
    }

    deinit {
        if listenSocket >= 0 {
            _ = Darwin.close(listenSocket)
        }
    }
}
