import Darwin
import Foundation
import HATVModels
import Network
import Observation

/// Lightweight local HTTP pairing server running on Apple TV during onboarding.
/// Displays a QR code that opens a clean mobile page on the user's iPhone over LAN so they can
/// send their Home Assistant URL and access token to Apple TV without typing on the Siri Remote.
@MainActor
@Observable
public final class LocalPairingServer {
    public private(set) var pairingURL: URL?
    public private(set) var pinCode: String = ""
    public private(set) var isRunning = false
    public private(set) var lastError: String?
    public var prefilledServerURL: URL?

    public var onCredentialsReceived: (@MainActor (PairedCredentials) -> Void)?

    private var listener: NWListener?
    private let queue = DispatchQueue(label: "app.delattre.me.HATV.pairing")

    public init() {}

    public func start(prefilledServerURL: URL? = nil) {
        stop()
        self.prefilledServerURL = prefilledServerURL
        self.lastError = nil

        let generatedPin = String(format: "%06d", Int.random(in: 100_000...999_999))
        self.pinCode = generatedPin

        do {
            let listener = try NWListener(using: .tcp)
            self.listener = listener

            listener.stateUpdateHandler = { [weak self] state in
                Task { @MainActor in
                    guard let self else { return }
                    switch state {
                    case .ready:
                        self.isRunning = true
                        if let port = listener.port?.rawValue,
                           let ip = Self.localIPv4Address() {
                            self.pairingURL = URL(string: "http://\(ip):\(port)/?pin=\(generatedPin)")
                        } else {
                            self.lastError = "Unable to determine Apple TV local Wi-Fi IP address."
                        }
                    case .failed(let error):
                        self.isRunning = false
                        self.lastError = error.localizedDescription
                    case .cancelled:
                        self.isRunning = false
                    default:
                        break
                    }
                }
            }

            let prefilled = prefilledServerURL?.absoluteString ?? ""
            listener.newConnectionHandler = { [weak self] connection in
                self?.handle(connection: connection, expectedPin: generatedPin, prefilledURL: prefilled)
            }

            listener.start(queue: queue)
        } catch {
            lastError = error.localizedDescription
        }
    }

    public func stop() {
        listener?.cancel()
        listener = nil
        isRunning = false
        pairingURL = nil
    }

    nonisolated private func handle(connection: NWConnection, expectedPin: String, prefilledURL: String) {
        connection.start(queue: queue)
        receiveFullHTTPRequest(on: connection, accumulated: Data()) { [weak self] rawRequest in
            guard let self, let rawRequest else {
                connection.cancel()
                return
            }

            let parsed = Self.parseHTTPRequest(rawRequest)
            if parsed.method == "POST", parsed.path.hasPrefix("/pair") {
                let fields = Self.parseFormURLEncoded(parsed.body)
                let submittedPin = fields["pin"]?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
                let serverName = fields["name"]?.trimmingCharacters(in: .whitespacesAndNewlines) ?? "Home Assistant"
                let urlRaw = fields["url"] ?? ""
                let remoteRaw = fields["remote_url"] ?? ""
                let token = fields["token"]?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""

                guard submittedPin == expectedPin else {
                    Self.sendHTML(
                        Self.resultHTML(title: "Invalid PIN", message: "The pairing PIN did not match the code on your TV.", success: false),
                        status: "403 Forbidden",
                        over: connection
                    )
                    return
                }

                guard let baseURL = HAURLNormalizer.normalize(urlRaw), !token.isEmpty else {
                    Self.sendHTML(
                        Self.resultHTML(title: "Missing Details", message: "Please enter a valid Home Assistant URL and long-lived access token.", success: false),
                        status: "400 Bad Request",
                        over: connection
                    )
                    return
                }

                let remoteURL = remoteRaw.isEmpty ? nil : HAURLNormalizer.normalize(remoteRaw)
                let credentials = PairedCredentials(
                    serverName: serverName.isEmpty ? "Home Assistant" : serverName,
                    baseURL: baseURL,
                    remoteURL: remoteURL,
                    accessToken: token
                )

                Self.sendHTML(
                    Self.resultHTML(title: "Sent to Apple TV", message: "Check your TV — HATV is connecting to \(credentials.serverName) now.", success: true),
                    status: "200 OK",
                    over: connection
                )

                Task { @MainActor [weak self] in
                    self?.onCredentialsReceived?(credentials)
                }
            } else {
                let html = Self.pairingPageHTML(pin: expectedPin, prefilledURL: prefilledURL)
                Self.sendHTML(html, status: "200 OK", over: connection)
            }
        }
    }

    nonisolated private func receiveFullHTTPRequest(
        on connection: NWConnection,
        accumulated: Data,
        completion: @escaping @Sendable (String?) -> Void
    ) {
        connection.receive(minimumIncompleteLength: 1, maximumLength: 65_536) { [weak self] data, _, isComplete, error in
            if error != nil {
                completion(nil)
                return
            }

            var buffer = accumulated
            if let data {
                buffer.append(data)
            }

            if let separatorRange = buffer.range(of: Data("\r\n\r\n".utf8)) {
                let headerData = buffer[..<separatorRange.lowerBound]
                let bodyCount = buffer.count - separatorRange.upperBound
                let expectedLength = Self.contentLength(fromHeaderData: headerData)

                if bodyCount >= expectedLength || isComplete {
                    completion(String(data: buffer, encoding: .utf8))
                    return
                }
            } else if isComplete {
                completion(String(data: buffer, encoding: .utf8))
                return
            }

            guard let self, buffer.count < 262_144 else {
                completion(String(data: buffer, encoding: .utf8))
                return
            }
            self.receiveFullHTTPRequest(on: connection, accumulated: buffer, completion: completion)
        }
    }

    nonisolated private static func contentLength(fromHeaderData headerData: Data) -> Int {
        guard let headerString = String(data: headerData, encoding: .utf8) else { return 0 }
        for line in headerString.components(separatedBy: "\r\n") {
            let parts = line.split(separator: ":", maxSplits: 1)
            if parts.count == 2,
               parts[0].trimmingCharacters(in: .whitespaces).lowercased() == "content-length",
               let length = Int(parts[1].trimmingCharacters(in: .whitespaces)) {
                return max(0, length)
            }
        }
        return 0
    }

    nonisolated private static func sendHTML(_ html: String, status: String, over connection: NWConnection) {
        let bodyData = Data(html.utf8)
        let headers = [
            "HTTP/1.1 \(status)",
            "Content-Type: text/html; charset=utf-8",
            "Content-Length: \(bodyData.count)",
            "Connection: close",
            "",
            "",
        ].joined(separator: "\r\n")
        var response = Data(headers.utf8)
        response.append(bodyData)

        connection.send(content: response, completion: .contentProcessed { _ in
            connection.cancel()
        })
    }

    nonisolated public static func parseHTTPRequest(_ raw: String) -> (method: String, path: String, body: String) {
        let parts = raw.components(separatedBy: "\r\n\r\n")
        let headerSection = parts.first ?? ""
        let body = parts.count > 1 ? parts.dropFirst().joined(separator: "\r\n\r\n") : ""
        let requestLine = headerSection.components(separatedBy: "\r\n").first ?? ""
        let tokens = requestLine.split(separator: " ")
        let method = tokens.first.map(String.init) ?? "GET"
        let path = tokens.count > 1 ? String(tokens[1]) : "/"
        return (method, path, body)
    }

    nonisolated public static func parseFormURLEncoded(_ body: String) -> [String: String] {
        var result: [String: String] = [:]
        for pair in body.split(separator: "&") {
            let kv = pair.split(separator: "=", maxSplits: 1)
            guard let rawKey = kv.first else { continue }
            let rawValue = kv.count > 1 ? String(kv[1]) : ""
            let key = String(rawKey).replacingOccurrences(of: "+", with: " ").removingPercentEncoding ?? String(rawKey)
            let value = rawValue.replacingOccurrences(of: "+", with: " ").removingPercentEncoding ?? rawValue
            result[key] = value
        }
        return result
    }

    nonisolated private static func localIPv4Address() -> String? {
        var ifaddr: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&ifaddr) == 0, let firstAddr = ifaddr else { return nil }
        defer { freeifaddrs(ifaddr) }

        var fallback: String?
        var cursor: UnsafeMutablePointer<ifaddrs>? = firstAddr
        while let current = cursor {
            let interface = current.pointee
            let addrFamily = interface.ifa_addr.pointee.sa_family
            if addrFamily == UInt8(AF_INET) {
                let name = String(cString: interface.ifa_name)
                var hostname = [CChar](repeating: 0, count: Int(NI_MAXHOST))
                getnameinfo(
                    interface.ifa_addr,
                    socklen_t(interface.ifa_addr.pointee.sa_len),
                    &hostname,
                    socklen_t(hostname.count),
                    nil,
                    0,
                    NI_NUMERICHOST
                )
                let address = String(cString: hostname)
                if name == "en0" || name == "en1" {
                    return address
                }
                if address != "127.0.0.1" {
                    fallback = address
                }
            }
            cursor = interface.ifa_next
        }
        return fallback
    }

    nonisolated private static func pairingPageHTML(pin: String, prefilledURL: String) -> String {
        let escapedURL = prefilledURL.replacingOccurrences(of: "\"", with: "&quot;")
        let profileLink = prefilledURL.isEmpty ? "" : """
        <a class="secondary" href="\(escapedURL)/profile/security" target="_blank">Open Home Assistant Security Profile ↗</a>
        """
        return """
        <!doctype html>
        <html lang="en">
        <head>
          <meta charset="utf-8" />
          <meta name="viewport" content="width=device-width,initial-scale=1" />
          <title>Pair Home Assistant for Apple TV</title>
          <style>
            :root { color-scheme: dark; }
            body { font-family: -apple-system, BlinkMacSystemFont, sans-serif; background: #07111c; color: #f5f7fa; margin: 0; padding: 24px; }
            .card { max-width: 460px; margin: 0 auto; background: rgba(255,255,255,0.06); border: 1px solid rgba(255,255,255,0.12); border-radius: 22px; padding: 24px; }
            h1 { margin: 0 0 8px; font-size: 24px; }
            p { color: #a7b8c9; line-height: 1.45; font-size: 15px; }
            label { display: block; font-size: 13px; font-weight: 600; color: #9fc5d8; margin: 16px 0 6px; }
            input, textarea { width: 100%; box-sizing: border-box; background: rgba(0,0,0,0.35); border: 1px solid rgba(255,255,255,0.18); border-radius: 12px; color: #fff; padding: 12px; font-size: 16px; }
            button, .secondary { display: block; width: 100%; box-sizing: border-box; text-align: center; text-decoration: none; border: 0; border-radius: 14px; padding: 14px; font-size: 16px; font-weight: 700; margin-top: 16px; cursor: pointer; }
            button { background: #009AC7; color: #fff; }
            .secondary { background: rgba(24,188,242,0.14); color: #67d7fa; }
            .pin { display: inline-block; background: rgba(24,188,242,0.18); color: #67d7fa; padding: 4px 10px; border-radius: 999px; font-weight: 700; letter-spacing: 2px; }
          </style>
        </head>
        <body>
          <div class="card">
            <h1>Home Assistant for Apple TV</h1>
            <p>Confirm PIN <span class="pin">\(pin)</span> matches your TV, then enter your server URL and a Long-Lived Access Token from your Home Assistant Profile → Security tab.</p>
            \(profileLink)
            <form method="POST" action="/pair">
              <input type="hidden" name="pin" value="\(pin)" />
              <label>Server Name</label>
              <input name="name" value="Home Assistant" placeholder="Home" />
              <label>Local Server URL</label>
              <input name="url" type="url" required value="\(escapedURL)" placeholder="http://homeassistant.local:8123" />
              <label>Remote URL (optional)</label>
              <input name="remote_url" type="url" placeholder="https://your-instance.ui.nabu.casa" />
              <label>Long-Lived Access Token</label>
              <textarea name="token" rows="3" required placeholder="Paste your Home Assistant token"></textarea>
              <button type="submit">Send to Apple TV</button>
            </form>
          </div>
        </body>
        </html>
        """
    }

    nonisolated private static func resultHTML(title: String, message: String, success: Bool) -> String {
        let color = success ? "#43A047" : "#DB4437"
        return """
        <!doctype html>
        <html lang="en">
        <head>
          <meta charset="utf-8" />
          <meta name="viewport" content="width=device-width,initial-scale=1" />
          <title>\(title)</title>
          <style>
            body { font-family: -apple-system, sans-serif; background: #07111c; color: #fff; display: flex; align-items: center; justify-content: center; min-height: 100vh; margin: 0; padding: 24px; }
            .card { max-width: 420px; text-align: center; background: rgba(255,255,255,0.06); border: 1px solid \(color); border-radius: 22px; padding: 28px; }
            h1 { color: \(color); margin-top: 0; }
            p { color: #c9d6e2; line-height: 1.5; }
          </style>
        </head>
        <body><div class="card"><h1>\(title)</h1><p>\(message)</p></div></body>
        </html>
        """
    }
}
