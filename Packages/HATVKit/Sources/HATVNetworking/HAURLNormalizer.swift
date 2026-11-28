import Foundation

public enum HAURLNormalizer {
    /// Normalizes a user-typed Home Assistant server URL.
    /// Defaults local hosts (`.local`, RFC1918 IPs, `localhost`) to `http://` and remote hosts to `https://`.
    public static func normalize(_ raw: String) -> URL? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }

        let withScheme: String
        if trimmed.contains("://") {
            withScheme = trimmed
        } else {
            let lower = trimmed.lowercased()
            let looksLocal = lower.hasPrefix("localhost")
                || lower.hasPrefix("127.")
                || lower.hasPrefix("10.")
                || lower.hasPrefix("192.168.")
                || lower.hasPrefix("172.")
                || lower.contains(".local")
                || lower.contains(":8123")
            withScheme = (looksLocal ? "http://" : "https://") + trimmed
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
    public static func resolve(path: String, relativeTo baseURL: URL) -> URL {
        if let absolute = URL(string: path), absolute.scheme != nil {
            return absolute
        }
        var base = baseURL
        if !base.absoluteString.hasSuffix("/") {
            base = URL(string: base.absoluteString + "/") ?? baseURL
        }
        let cleaned = path.hasPrefix("/") ? String(path.dropFirst()) : path
        return URL(string: cleaned, relativeTo: base)?.absoluteURL ?? baseURL.appendingPathComponent(cleaned)
    }
}
