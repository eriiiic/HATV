import Darwin
import Foundation
import HATVModels
import Network
import Observation
import os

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
    public var prefilledServerURL: URL? {
        didSet {
            let updated = prefilledServerURL?.absoluteString ?? ""
            sharedState.withLock { $0.prefilledURL = updated }
        }
    }

    public var onCredentialsReceived: (@MainActor (PairedCredentials) -> Void)?

    private struct SharedPairingState: Sendable {
        var expectedPin: String = ""
        var prefilledURL: String = ""
        var serverOrigin: String = ""
        var pendingOAuthBaseURL: String = ""
        var pendingOAuthRemoteURL: String = ""
        var pendingOAuthServerName: String = "Home Assistant"
        var failedAttempts: Int = 0
    }

    private var listener: NWListener?
    private var activePort: UInt16?
    private let queue = DispatchQueue(label: "app.delattre.me.HATV.pairing")
    private let sharedState = OSAllocatedUnfairLock(initialState: SharedPairingState())

    public init() {}

    public func start(prefilledServerURL: URL? = nil) {
        stop()
        self.prefilledServerURL = prefilledServerURL
        self.lastError = nil

        let generatedPin = Self.generateRandomPin()
        self.pinCode = generatedPin
        let prefilled = prefilledServerURL?.absoluteString ?? ""
        sharedState.withLock {
            $0.expectedPin = generatedPin
            $0.prefilledURL = prefilled
            $0.pendingOAuthBaseURL = ""
            $0.pendingOAuthRemoteURL = ""
            $0.pendingOAuthServerName = "Home Assistant"
            $0.failedAttempts = 0
        }

        do {
            let listener = try NWListener(using: .tcp)
            self.listener = listener

            listener.stateUpdateHandler = { [weak self] state in
                Task { @MainActor [weak self] in
                    guard let self, self.listener === listener else { return }
                    switch state {
                    case .ready:
                        self.isRunning = true
                        self.activePort = listener.port?.rawValue
                        self.refreshPairingURL()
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

            listener.newConnectionHandler = { [weak self] connection in
                self?.handle(connection: connection)
            }

            listener.start(queue: queue)
        } catch {
            lastError = error.localizedDescription
        }
    }

    /// Updates the pre-filled Home Assistant URL served to the mobile pairing form without dropping the active port or PIN.
    public func updatePrefilledServerURL(_ url: URL?) {
        self.prefilledServerURL = url
    }

    public func stop() {
        listener?.cancel()
        listener = nil
        activePort = nil
        isRunning = false
        pairingURL = nil
    }

    private func refreshPairingURL() {
        guard let port = activePort else { return }
        if let ip = Self.localIPv4Address() {
            let origin = "http://\(ip):\(port)"
            sharedState.withLock { $0.serverOrigin = origin }
            pairingURL = URL(string: "\(origin)/?pin=\(pinCode)")
            lastError = nil
        } else {
            pairingURL = nil
            lastError = "Unable to determine Apple TV local network IPv4 address."
        }
    }

    private func rotatePinAfterLockout() {
        let newPin = Self.generateRandomPin()
        pinCode = newPin
        sharedState.withLock {
            $0.expectedPin = newPin
            $0.failedAttempts = 0
        }
        refreshPairingURL()
    }

    nonisolated private static func generateRandomPin() -> String {
        String(format: "%06d", Int.random(in: 100_000...999_999))
    }

    nonisolated private func handle(connection: NWConnection) {
        let didFinish = OSAllocatedUnfairLock(initialState: false)
        connection.start(queue: queue)

        // Enforce 15-second connection read deadline against idle / slowloris sockets
        queue.asyncAfter(deadline: .now() + 15) {
            let shouldCancel = didFinish.withLock { finished -> Bool in
                guard !finished else { return false }
                finished = true
                return true
            }
            if shouldCancel {
                connection.cancel()
            }
        }

        receiveFullHTTPRequest(on: connection, accumulated: Data()) { [weak self] result in
            let canProceed = didFinish.withLock { finished -> Bool in
                guard !finished else { return false }
                finished = true
                return true
            }
            guard canProceed else { return }

            guard let self else {
                connection.cancel()
                return
            }

            switch result {
            case .failure(.payloadTooLarge):
                Self.sendHTML(
                    Self.resultHTML(
                        title: "Request Too Large",
                        message: "The pairing payload exceeded the maximum allowed size.",
                        success: false
                    ),
                    status: "413 Payload Too Large",
                    over: connection
                )
                return
            case .failure(.connectionClosed):
                connection.cancel()
                return
            case .success(let rawRequest):
                self.routeHTTPRequest(rawRequest, over: connection)
            }
        }
    }

    nonisolated private func routeHTTPRequest(_ rawRequest: String, over connection: NWConnection) {
        let parsed = Self.parseHTTPRequest(rawRequest)
        let snapshot = sharedState.withLock { $0 }

        if parsed.method == "POST", parsed.path.hasPrefix("/oauth-start") {
            let fields = Self.parseFormURLEncoded(parsed.body)
            let submittedPin = fields["pin"]?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            let serverName = fields["name"]?.trimmingCharacters(in: .whitespacesAndNewlines) ?? "Home Assistant"
            let urlRaw = fields["url"] ?? ""
            let remoteRaw = fields["remote_url"]?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""

            guard !snapshot.expectedPin.isEmpty, submittedPin == snapshot.expectedPin else {
                recordFailedPinAttempt()
                Self.sendHTML(
                    Self.resultHTML(title: "Invalid PIN", message: "The pairing PIN did not match your Apple TV. Please re-scan the QR code.", success: false),
                    status: "403 Forbidden",
                    over: connection
                )
                return
            }

            guard let baseURL = HAURLNormalizer.normalize(urlRaw), !snapshot.serverOrigin.isEmpty else {
                Self.sendHTML(
                    Self.resultHTML(title: "Invalid URL", message: "Enter a valid Home Assistant URL (for example http://homeassistant.local:8123).", success: false),
                    status: "400 Bad Request",
                    over: connection
                )
                return
            }

            sharedState.withLock {
                $0.pendingOAuthBaseURL = baseURL.absoluteString
                $0.pendingOAuthRemoteURL = remoteRaw
                $0.pendingOAuthServerName = serverName.isEmpty ? "Home Assistant" : serverName
            }

            let clientID = snapshot.serverOrigin + "/"
            let redirectURI = snapshot.serverOrigin + "/oauth-callback"
            var comps = URLComponents(url: baseURL.appendingPathComponent("auth/authorize"), resolvingAgainstBaseURL: false)
            comps?.queryItems = [
                URLQueryItem(name: "client_id", value: clientID),
                URLQueryItem(name: "redirect_uri", value: redirectURI),
                URLQueryItem(name: "state", value: snapshot.expectedPin),
            ]
            if let authorizeURL = comps?.url?.absoluteString {
                Self.sendRedirect(to: authorizeURL, over: connection)
            } else {
                Self.sendHTML(
                    Self.resultHTML(title: "OAuth Error", message: "Could not build Home Assistant authorization URL.", success: false),
                    status: "500 Internal Server Error",
                    over: connection
                )
            }
            return
        }

        if parsed.method == "GET", parsed.path.hasPrefix("/oauth-callback") {
            let stateParam = Self.queryParameter("state", inPath: parsed.path)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            let codeParam = Self.queryParameter("code", inPath: parsed.path)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""

            guard !snapshot.expectedPin.isEmpty, stateParam == snapshot.expectedPin, !codeParam.isEmpty,
                  let baseURL = HAURLNormalizer.normalize(snapshot.pendingOAuthBaseURL),
                  !snapshot.serverOrigin.isEmpty else {
                Self.sendHTML(
                    Self.resultHTML(title: "Sign-In Cancelled", message: "Authorization code was missing or expired. Re-scan the QR code on Apple TV to try again.", success: false),
                    status: "400 Bad Request",
                    over: connection
                )
                return
            }

            let clientID = snapshot.serverOrigin + "/"
            let serverName = snapshot.pendingOAuthServerName
            let remoteURL = snapshot.pendingOAuthRemoteURL.isEmpty ? nil : HAURLNormalizer.normalize(snapshot.pendingOAuthRemoteURL)

            Task { [weak self] in
                do {
                    let tokenURL = baseURL.appendingPathComponent("auth/token")
                    var req = URLRequest(url: tokenURL)
                    req.httpMethod = "POST"
                    req.timeoutInterval = 15
                    req.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
                    var bodyComps = URLComponents()
                    bodyComps.queryItems = [
                        URLQueryItem(name: "grant_type", value: "authorization_code"),
                        URLQueryItem(name: "code", value: codeParam),
                        URLQueryItem(name: "client_id", value: clientID),
                    ]
                    req.httpBody = bodyComps.percentEncodedQuery?.data(using: .utf8)

                    let (data, response) = try await URLSession.shared.data(for: req)
                    guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode),
                          let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                          let oauthToken = json["access_token"] as? String,
                          !oauthToken.isEmpty else {
                        Self.sendHTML(
                            Self.resultHTML(title: "Token Exchange Failed", message: "Home Assistant did not return an access token. You can still pair using the manual Long-Lived Access Token form.", success: false),
                            status: "502 Bad Gateway",
                            over: connection
                        )
                        return
                    }

                    // Exchange the 30-minute OAuth access token for a 10-year Home Assistant Long-Lived Access Token
                    // over WebSocket so the Apple TV stays authenticated indefinitely.
                    let finalToken = await Self.mintLongLivedAccessToken(
                        baseURL: baseURL,
                        shortLivedToken: oauthToken
                    ) ?? oauthToken

                    let credentials = PairedCredentials(
                        serverName: serverName,
                        baseURL: baseURL,
                        remoteURL: remoteURL,
                        accessToken: finalToken
                    )

                    Self.sendHTML(
                        Self.resultHTML(
                            title: "Signed In to Apple TV",
                            message: "Check your TV — HATV is now connected to \(credentials.serverName).",
                            success: true
                        ),
                        status: "200 OK",
                        over: connection
                    )

                    await MainActor.run { [weak self] in
                        self?.onCredentialsReceived?(credentials)
                    }
                } catch {
                    Self.sendHTML(
                        Self.resultHTML(title: "Connection Error", message: "Could not reach Home Assistant to finish sign-in: \(error.localizedDescription)", success: false),
                        status: "502 Bad Gateway",
                        over: connection
                    )
                }
            }
            return
        }

        if parsed.method == "POST", parsed.path.hasPrefix("/pair") {
            let fields = Self.parseFormURLEncoded(parsed.body)
            let submittedPin = fields["pin"]?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            let serverName = fields["name"]?.trimmingCharacters(in: .whitespacesAndNewlines) ?? "Home Assistant"
            let urlRaw = fields["url"] ?? ""
            let remoteRaw = fields["remote_url"] ?? ""
            let token = fields["token"]?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""

            guard !snapshot.expectedPin.isEmpty, submittedPin == snapshot.expectedPin else {
                recordFailedPinAttempt()
                Self.sendHTML(
                    Self.resultHTML(
                        title: "Invalid PIN",
                        message: "The pairing PIN did not match the code on your Apple TV. Re-scan the QR code on your TV if the PIN refreshed.",
                        success: false
                    ),
                    status: "403 Forbidden",
                    over: connection
                )
                return
            }

            guard let baseURL = HAURLNormalizer.normalize(urlRaw), !token.isEmpty else {
                Self.sendHTML(
                    Self.resultHTML(
                        title: "Missing Details",
                        message: "Please enter a valid Home Assistant URL and long-lived access token.",
                        success: false
                    ),
                    status: "400 Bad Request",
                    over: connection
                )
                return
            }

            let trimmedRemote = remoteRaw.trimmingCharacters(in: .whitespacesAndNewlines)
            let remoteURL: URL?
            if trimmedRemote.isEmpty {
                remoteURL = nil
            } else if let normalizedRemote = HAURLNormalizer.normalize(trimmedRemote) {
                remoteURL = normalizedRemote
            } else {
                Self.sendHTML(
                    Self.resultHTML(
                        title: "Invalid Remote URL",
                        message: "The optional Remote URL could not be parsed. Leave it blank or enter a valid https:// address.",
                        success: false
                    ),
                    status: "400 Bad Request",
                    over: connection
                )
                return
            }

            let credentials = PairedCredentials(
                serverName: serverName.isEmpty ? "Home Assistant" : serverName,
                baseURL: baseURL,
                remoteURL: remoteURL,
                accessToken: token
            )

            Self.sendHTML(
                Self.resultHTML(
                    title: "Sent to Apple TV",
                    message: "Check your TV — HATV is connecting to \(credentials.serverName) now.",
                    success: true
                ),
                status: "200 OK",
                over: connection
            )

            Task { @MainActor [weak self] in
                self?.onCredentialsReceived?(credentials)
            }
        } else {
            let queryPin = Self.queryParameter("pin", inPath: parsed.path)?
                .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            guard !snapshot.expectedPin.isEmpty, queryPin == snapshot.expectedPin else {
                if !queryPin.isEmpty {
                    recordFailedPinAttempt()
                }
                Self.sendHTML(
                    Self.resultHTML(
                        title: "Scan QR Code on Apple TV",
                        message: "To pair securely, point your iPhone or Android camera at the QR code shown on your Apple TV screen.",
                        success: false
                    ),
                    status: "403 Forbidden",
                    over: connection
                )
                return
            }

            let html = Self.pairingPageHTML(pin: snapshot.expectedPin, prefilledURL: snapshot.prefilledURL)
            Self.sendHTML(html, status: "200 OK", over: connection)
        }
    }

    nonisolated private func recordFailedPinAttempt() {
        let shouldRotate = sharedState.withLock { state -> Bool in
            state.failedAttempts += 1
            return state.failedAttempts >= 5
        }
        if shouldRotate {
            Task { @MainActor [weak self] in
                self?.rotatePinAfterLockout()
            }
        }
    }

    private enum ReceiveError: Error {
        case connectionClosed
        case payloadTooLarge
    }

    nonisolated private func receiveFullHTTPRequest(
        on connection: NWConnection,
        accumulated: Data,
        completion: @escaping @Sendable (Result<String, ReceiveError>) -> Void
    ) {
        connection.receive(minimumIncompleteLength: 1, maximumLength: 65_536) { [weak self] data, _, isComplete, error in
            if error != nil {
                completion(.failure(.connectionClosed))
                return
            }

            var buffer = accumulated
            if let data {
                buffer.append(data)
            }

            if buffer.count > 262_144 {
                completion(.failure(.payloadTooLarge))
                return
            }

            if let separatorRange = buffer.range(of: Data("\r\n\r\n".utf8)) {
                let headerData = buffer[..<separatorRange.lowerBound]
                let bodyCount = buffer.count - separatorRange.upperBound
                let expectedLength = Self.contentLength(fromHeaderData: headerData)

                if expectedLength > 262_144 {
                    completion(.failure(.payloadTooLarge))
                    return
                }

                if bodyCount >= expectedLength || isComplete {
                    if let decoded = String(data: buffer, encoding: .utf8) {
                        completion(.success(decoded))
                    } else {
                        completion(.failure(.connectionClosed))
                    }
                    return
                }
            } else if isComplete {
                if let decoded = String(data: buffer, encoding: .utf8), !decoded.isEmpty {
                    completion(.success(decoded))
                } else {
                    completion(.failure(.connectionClosed))
                }
                return
            }

            guard let self else {
                completion(.failure(.connectionClosed))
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
            "Cache-Control: no-store, no-cache, must-revalidate",
            "X-Frame-Options: DENY",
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

    nonisolated public static func queryParameter(_ name: String, inPath path: String) -> String? {
        let normalized = path.hasPrefix("/") ? path : "/" + path
        let components = URLComponents(string: "http://localhost" + normalized)
        return components?.queryItems?.first(where: { $0.name == name })?.value
    }

    nonisolated public static func escapeHTML(_ raw: String) -> String {
        var out = ""
        out.reserveCapacity(raw.count)
        for ch in raw {
            switch ch {
            case "&": out.append("&amp;")
            case "<": out.append("&lt;")
            case ">": out.append("&gt;")
            case "\"": out.append("&quot;")
            case "'": out.append("&#39;")
            default: out.append(ch)
            }
        }
        return out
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
            cursor = interface.ifa_next

            let flags = Int32(interface.ifa_flags)
            guard (flags & IFF_UP) != 0,
                  (flags & IFF_LOOPBACK) == 0,
                  let addrPtr = interface.ifa_addr else {
                continue
            }

            if addrPtr.pointee.sa_family == UInt8(AF_INET) {
                let name = String(cString: interface.ifa_name)
                var hostname = [CChar](repeating: 0, count: Int(NI_MAXHOST))
                let rc = getnameinfo(
                    addrPtr,
                    socklen_t(addrPtr.pointee.sa_len),
                    &hostname,
                    socklen_t(hostname.count),
                    nil,
                    0,
                    NI_NUMERICHOST
                )
                guard rc == 0 else { continue }
                let utf8Bytes = hostname.prefix(while: { $0 != 0 }).map { UInt8(bitPattern: $0) }
                let address = String(decoding: utf8Bytes, as: UTF8.self)
                guard !address.isEmpty,
                      address != "127.0.0.1",
                      !address.hasPrefix("169.254.") else {
                    continue
                }
                if name == "en0" || name == "en1" {
                    return address
                }
                if fallback == nil {
                    fallback = address
                }
            }
        }
        return fallback
    }

    nonisolated private static func sendRedirect(to location: String, over connection: NWConnection) {
        let header = "HTTP/1.1 302 Found\r\nLocation: \(location)\r\nContent-Length: 0\r\nConnection: close\r\n\r\n"
        connection.send(content: Data(header.utf8), completion: .contentProcessed { _ in
            connection.cancel()
        })
    }

    nonisolated private static func pairingPageHTML(pin: String, prefilledURL: String) -> String {
        let escapedPin = escapeHTML(pin)
        let escapedURL = escapeHTML(prefilledURL)
        let profileLink = prefilledURL.isEmpty ? "" : """
        <a class="secondary" href="\(escapedURL)/profile/security" target="_blank" rel="noopener noreferrer">Open Home Assistant Security Profile ↗</a>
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
            label { display: block; font-size: 13px; font-weight: 600; color: #9fc5d8; margin: 14px 0 6px; }
            input, textarea { width: 100%; box-sizing: border-box; background: rgba(0,0,0,0.35); border: 1px solid rgba(255,255,255,0.18); border-radius: 12px; color: #fff; padding: 12px; font-size: 16px; }
            button, .secondary { display: block; width: 100%; box-sizing: border-box; text-align: center; text-decoration: none; border: 0; border-radius: 14px; padding: 14px; font-size: 16px; font-weight: 700; margin-top: 16px; cursor: pointer; }
            button { background: #009AC7; color: #fff; }
            .secondary { background: rgba(24,188,242,0.14); color: #67d7fa; }
            .note { font-size: 13px; opacity: 0.75; }
            .pin { display: inline-block; background: rgba(24,188,242,0.18); color: #67d7fa; padding: 4px 10px; border-radius: 999px; font-weight: 700; letter-spacing: 2px; }
            details { margin-top: 22px; border-top: 1px solid rgba(255,255,255,0.12); padding-top: 14px; }
            summary { cursor: pointer; font-weight: 600; color: #9fc5d8; font-size: 14px; }
          </style>
        </head>
        <body>
          <div class="card">
            <h1>Home Assistant for Apple TV</h1>
            <p>Confirm PIN <span class="pin">\(escapedPin)</span> matches your TV, then sign in directly with your Home Assistant account — no manual token needed.</p>
            <p class="note">Only pair on your own home Wi-Fi: this page talks to your Apple TV over your local network without encryption.</p>
            <form method="POST" action="/oauth-start" autocomplete="off">
              <input type="hidden" name="pin" value="\(escapedPin)" />
              <label>Server Name</label>
              <input name="name" value="Home Assistant" placeholder="Home" />
              <label>Home Assistant URL</label>
              <input name="url" type="url" required value="\(escapedURL)" placeholder="http://homeassistant.local:8123" />
              <label>Remote URL (optional)</label>
              <input name="remote_url" type="url" placeholder="https://your-instance.ui.nabu.casa" />
              <button type="submit">Sign In with Home Assistant</button>
            </form>
            <details>
              <summary>Or pair manually with a Long-Lived Access Token</summary>
              \(profileLink)
              <form method="POST" action="/pair" autocomplete="off">
                <input type="hidden" name="pin" value="\(escapedPin)" />
                <label>Server Name</label>
                <input name="name" value="Home Assistant" placeholder="Home" />
                <label>Local Server URL</label>
                <input name="url" type="url" required value="\(escapedURL)" placeholder="http://homeassistant.local:8123" />
                <label>Remote URL (optional)</label>
                <input name="remote_url" type="url" placeholder="https://your-instance.ui.nabu.casa" />
                <label>Long-Lived Access Token</label>
                <textarea name="token" rows="3" required placeholder="Paste your Home Assistant token"></textarea>
                <button type="submit">Send Token to Apple TV</button>
              </form>
            </details>
          </div>
        </body>
        </html>
        """
    }

    nonisolated private static func resultHTML(title: String, message: String, success: Bool) -> String {
        let color = success ? "#43A047" : "#DB4437"
        let safeTitle = escapeHTML(title)
        let safeMessage = escapeHTML(message)
        return """
        <!doctype html>
        <html lang="en">
        <head>
          <meta charset="utf-8" />
          <meta name="viewport" content="width=device-width,initial-scale=1" />
          <title>\(safeTitle)</title>
          <style>
            body { font-family: -apple-system, sans-serif; background: #07111c; color: #fff; display: flex; align-items: center; justify-content: center; min-height: 100vh; margin: 0; padding: 24px; }
            .card { max-width: 420px; text-align: center; background: rgba(255,255,255,0.06); border: 1px solid \(color); border-radius: 22px; padding: 28px; }
            h1 { color: \(color); margin-top: 0; }
            p { color: #c9d6e2; line-height: 1.5; }
          </style>
        </head>
        <body><div class="card"><h1>\(safeTitle)</h1><p>\(safeMessage)</p></div></body>
        </html>
        """
    }

    /// Exchanges a short-lived Home Assistant OAuth `access_token` (30-minute lifespan) for a
    /// 10-year Long-Lived Access Token over `<ha>/api/websocket` (`auth/long_lived_access_token`).
    nonisolated private static func mintLongLivedAccessToken(baseURL: URL, shortLivedToken: String) async -> String? {
        guard var comps = URLComponents(url: baseURL, resolvingAgainstBaseURL: false) else { return nil }
        comps.scheme = (comps.scheme?.lowercased() == "https") ? "wss" : "ws"
        comps.path = "/api/websocket"
        guard let wsURL = comps.url else { return nil }

        let task = URLSession.shared.webSocketTask(with: wsURL)
        task.resume()
        defer { task.cancel(with: .goingAway, reason: nil) }

        func receiveJSON() async -> [String: Any]? {
            guard let msg = try? await task.receive() else { return nil }
            let data: Data?
            switch msg {
            case .string(let s): data = s.data(using: .utf8)
            case .data(let d): data = d
            @unknown default: data = nil
            }
            guard let data else { return nil }
            return (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
        }

        func sendJSON(_ payload: [String: Any]) async -> Bool {
            guard let data = try? JSONSerialization.data(withJSONObject: payload),
                  let text = String(data: data, encoding: .utf8) else { return false }
            return (try? await task.send(.string(text))) != nil
        }

        // 1. Expect auth_required
        guard let hello = await receiveJSON(),
              (hello["type"] as? String) == "auth_required" else { return nil }

        // 2. Authenticate with short-lived OAuth token
        guard await sendJSON(["type": "auth", "access_token": shortLivedToken]),
              let authResp = await receiveJSON(),
              (authResp["type"] as? String) == "auth_ok" else { return nil }

        // 3. Mint a 10-year Long-Lived Access Token
        let stamp = ISO8601DateFormatter().string(from: Date())
        guard await sendJSON([
            "id": 1,
            "type": "auth/long_lived_access_token",
            "client_name": "HASS TV Companion (Apple TV \(stamp.prefix(10)))",
            "lifespan": 3650,
        ]),
              let result = await receiveJSON(),
              (result["success"] as? Bool) == true,
              let longLived = result["result"] as? String,
              !longLived.isEmpty else {
            return nil
        }

        return longLived
    }
}
