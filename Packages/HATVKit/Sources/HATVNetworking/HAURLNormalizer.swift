import Foundation

public enum HAURLNormalizer {
    /// Normalizes a user-typed Home Assistant server URL.
    /// Defaults private LAN / Tailscale / `.local` / `.lan` / `.home.arpa` hosts to `http://`
    /// and public domain/IP hosts to `https://`.
    public static func normalize(_ raw: String) -> URL? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }

        let withScheme: String
        if trimmed.contains("://") {
            withScheme = trimmed
        } else {
            let hostPart = extractHostCandidate(from: trimmed)
            withScheme = (isLikelyLocalHost(hostPart) ? "http://" : "https://") + trimmed
        }

        guard var components = URLComponents(string: withScheme),
              let scheme = components.scheme?.lowercased(),
              (scheme == "http" || scheme == "https"),
              let host = components.host,
              !host.isEmpty else {
            return nil
        }

        while components.path.hasSuffix("/") && components.path != "/" {
            components.path.removeLast()
        }
        if components.path == "/" {
            components.path = ""
        }

        return components.url
    }

    /// Resolves a Home Assistant relative path (like `/api/camera_proxy/...`) against a server base URL.
    /// Only allows `http` and `https` absolute URLs to pass through directly.
    public static func resolve(path: String, relativeTo baseURL: URL) -> URL {
        let trimmed = path.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return baseURL }

        if let parsed = URL(string: trimmed), let scheme = parsed.scheme?.lowercased() {
            if (scheme == "http" || scheme == "https"), parsed.host != nil {
                return parsed
            }
            // Reject non-HTTP(S) schemes (e.g. javascript:, file:, data:) rather than letting relativeTo adopt them
            return baseURL
        }

        // Guard against protocol-relative `//evil.example/x` overriding baseURL.host
        if trimmed.hasPrefix("//") {
            return baseURL
        }

        var base = baseURL
        if !base.absoluteString.hasSuffix("/") {
            base = URL(string: base.absoluteString + "/") ?? baseURL
        }
        let cleaned = trimmed.hasPrefix("/") ? String(trimmed.dropFirst()) : trimmed
        if let resolved = URL(string: cleaned, relativeTo: base)?.absoluteURL,
           let resolvedScheme = resolved.scheme?.lowercased(),
           (resolvedScheme == "http" || resolvedScheme == "https"),
           resolved.host == baseURL.host {
            return resolved
        }
        return baseURL.appendingPathComponent(cleaned)
    }

    private static func extractHostCandidate(from rawWithoutScheme: String) -> String {
        let beforePath = rawWithoutScheme.split(separator: "/", maxSplits: 1).first.map(String.init) ?? rawWithoutScheme
        if beforePath.hasPrefix("["), let closeBracket = beforePath.firstIndex(of: "]") {
            return String(beforePath[...closeBracket]).lowercased()
        }
        return (beforePath.split(separator: ":", maxSplits: 1).first.map(String.init) ?? beforePath).lowercased()
    }

    private static func isLikelyLocalHost(_ host: String) -> Bool {
        if host == "localhost"
            || host.hasPrefix("127.")
            || host.hasPrefix("10.")
            || host.hasPrefix("192.168.")
            || host.hasSuffix(".local")
            || host.hasSuffix(".lan")
            || host.hasSuffix(".home.arpa")
            || host == "[::1]"
            || host.hasPrefix("[fe80:")
            || host.hasPrefix("[fd")
            || host.hasPrefix("[fc")
            || !host.contains(".") && !host.hasPrefix("[") {
            return true
        }

        let octets = host.split(separator: ".").compactMap { Int($0) }
        if octets.count == 4 {
            // RFC 1918 172.16.0.0/12 (172.16.x.x – 172.31.x.x)
            if octets[0] == 172, (16...31).contains(octets[1]) {
                return true
            }
            // Tailscale / Carrier-Grade NAT 100.64.0.0/10 (100.64.x.x – 100.127.x.x)
            if octets[0] == 100, (64...127).contains(octets[1]) {
                return true
            }
        }

        return false
    }
}
